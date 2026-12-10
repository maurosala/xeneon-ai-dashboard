import Foundation

/// The Activity Stream's events, newest first, at most `AppConstants.activityLogCapacity`: over it the oldest tool
/// change goes, and the oldest state change only when no tool change is left, so a busy session's tools never push
/// the state changes out. Never
/// `Codable`: it lives in memory only. `DashboardEngine` feeds it from each session's snapshots before and after a
/// change (`record`) and seeds it with the launch replay (`seed`).
///
/// An event equal on `(sessionKey, kind, at)` to one already held is skipped, so the same change seen by the hooks
/// and by the `claude agents` merge, or by the first pass and the replay, is logged once. A failure's category is not
/// part of that identity (`ActivityEvent.ID`), nor is an approval's tool: a `failed(kind)` meeting a held
/// `failed(nil)`, or a `needsApproval(_, tool:)` meeting a held one without a tool, replaces it, so what the replay
/// cannot know is kept.
public struct ActivityLog: Equatable, Sendable {
    public private(set) var events: [ActivityEvent] = []

    public init() {}

    /// Logs what changed between `before` and `after` (nil: the session is not known, or no longer), at `at`:
    /// - a state change gives a primary line: a new session, another kind of state, a new wait (another `since`),
    ///   or `ended` when the session goes away; `failure` is the category of a failed one;
    /// - a working session whose last action names another tool gives a secondary line. The same tool repeated
    ///   gives nothing, nor does a working session whose `since` is all that moved.
    public mutating func record(
        before: SessionSnapshot?, after: SessionSnapshot?, at: Date, source: ActivitySource,
        failure: StopFailureKind? = nil
    ) {
        recordStateChange(before: before, after: after, at: at, source: source, failure: failure)
        guard let after, after.state.isWorking, let tool = after.lastAction, !tool.isEmpty,
              tool != before?.lastAction else { return }
        insert(ActivityEvent(at: at, provider: after.provider, sessionKey: after.id, project: after.project,
                             kind: .toolChanged(tool), source: source))
    }

    /// The primary line of `record`, alone: for a source whose tool names come from elsewhere.
    mutating func recordStateChange(
        before: SessionSnapshot?, after: SessionSnapshot?, at: Date, source: ActivitySource,
        failure: StopFailureKind? = nil
    ) {
        guard let subject = after ?? before, let kind = Self.stateChange(from: before, to: after, failure: failure)
        else { return }
        insert(ActivityEvent(at: at, provider: subject.provider, sessionKey: subject.id, project: subject.project,
                             kind: kind, source: source))
    }

    /// Whether the session's newest event is `ended` (a later event means it was resumed).
    public func hasEnded(_ sessionKey: SessionSnapshot.ID) -> Bool {
        events.first { $0.sessionKey == sessionKey }?.kind == .ended
    }

    /// Adds events from elsewhere (the launch replay, newest first), skipping those already held.
    public mutating func seed(with seeded: [ActivityEvent]) {
        for event in seeded.reversed() { insert(event) }
    }

    private static func stateChange(
        from before: SessionSnapshot?, to after: SessionSnapshot?, failure: StopFailureKind?
    ) -> ActivityKind? {
        guard let after else { return before == nil ? nil : .ended }
        if let previous = before?.state, previous.hasSameKind(as: after.state),
           !after.state.isWaiting || previous.since == after.state.since {
            return nil
        }
        return ActivityKind(entering: after.state, failure: failure, tool: after.lastAction)
    }

    /// Keeps `events` newest first; among equal times the later insert counts as newer. Over capacity the oldest
    /// secondary line goes first, the oldest primary one only when no secondary is left.
    private mutating func insert(_ event: ActivityEvent) {
        if let held = events.firstIndex(where: { $0.id == event.id }) {
            if events[held].kind.isLessSpecific, event.kind != events[held].kind, !event.kind.isLessSpecific {
                events[held] = event
            }
            return
        }
        let index = events.firstIndex { $0.at <= event.at } ?? events.endIndex
        events.insert(event, at: index)
        while events.count > AppConstants.activityLogCapacity {
            events.remove(at: events.lastIndex { !$0.isPrimary } ?? events.index(before: events.endIndex))
        }
    }
}
