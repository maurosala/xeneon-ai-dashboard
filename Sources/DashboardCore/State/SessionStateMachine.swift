import Foundation

/// Folds `SessionEvent`s into per-session state and derives time-based expiry at read time.
/// Codable so the engine can save it and restore it after a restart; Equatable so the engine saves only changes.
///
/// Expiry (read time): working with no event for `workingIdleExpiry` → idle; ready answer or failed run older than
/// `finishedWaitExpiry` → idle; permission/question wait with no event for `blockedWaitExpiry` → idle (Ruling R10).
/// A tool with an empty name (any provider) leaves the last action as it was: it names nothing. An event's `action`
/// (Codex's `request_permissions` wait, Claude's permission request) becomes the last action too.
/// Claude's async tool start and permission request for one tool are one pair, in either order
/// (`ClaudePermissionPairing`): the permission wait wins.
/// A session is kept while it is blocked on the user and not expired, or had an event in `recentSessionWindow`.
public struct SessionStateMachine: Sendable, Codable, Equatable {
    private struct Entry: Sendable, Codable, Equatable {
        let provider: Provider
        let sessionId: String
        var project: String
        var state: SessionState
        var lastAction: String?
        var lastEventAt: Date
        /// The tool Claude's main session started with its last event, if that event was a tool start.
        var lastToolStart: ToolMark?
        /// The tool of the Claude permission request the session waits on.
        var permissionWait: ToolMark?
    }

    private var entries: [SessionSnapshot.ID: Entry] = [:]
    /// When each session ended, so older events delivered late cannot resurrect it.
    private var endedAt: [SessionSnapshot.ID: Date] = [:]

    public init() {}

    public mutating func apply(_ event: SessionEvent) {
        let key = Self.key(for: event)
        if let existing = entries[key], event.timestamp < existing.lastEventAt {
            if let paired = Self.pairedLatePermission(existing, event) { entries[key] = paired }
            return
        }
        if event.kind == .ended {
            entries[key] = nil
            endedAt[key] = max(event.timestamp, endedAt[key] ?? .distantPast)
        } else {
            if let ended = endedAt[key], event.timestamp < ended { return }
            guard !Self.isIgnored(event, by: entries[key]) else { return }
            endedAt[key] = nil
            entries[key] = Self.updated(entries[key], by: event)
        }
        pruneTombstones(before: event.timestamp.addingTimeInterval(-AppConstants.recentSessionWindow))
    }

    /// Forgets sessions that no longer show at `now` and tombstones older than `recentSessionWindow`,
    /// so the saved state stays bounded.
    public mutating func prune(at now: Date) {
        entries = entries.filter { Self.isRetained($0.value, at: now) }
        pruneTombstones(before: now.addingTimeInterval(-AppConstants.recentSessionWindow))
    }

    private mutating func pruneTombstones(before cutoff: Date) {
        endedAt = endedAt.filter { $0.value >= cutoff }
    }

    /// When each known session last had an event, and when ended ones ended.
    var activity: HookActivity {
        HookActivity(lastEventAt: entries.mapValues(\.lastEventAt), endedAt: endedAt)
    }

    public func snapshots(at now: Date) -> [SessionSnapshot] {
        entries.values
            .compactMap { Self.snapshot(of: $0, at: now) }
            .sorted(by: SessionSnapshot.isOrderedBefore)
    }

    /// One session as `snapshots(at:)` shows it; nil when unknown or no longer shown. The activity log compares it
    /// before and after each event.
    func snapshot(for key: SessionSnapshot.ID, at now: Date) -> SessionSnapshot? {
        entries[key].flatMap { Self.snapshot(of: $0, at: now) }
    }

    // MARK: - Applying events

    private static func key(for event: SessionEvent) -> SessionSnapshot.ID {
        event.sessionKey
    }

    /// Events that must not touch the session at all (not even its last-event time):
    /// - a heartbeat for a session that is not working (it cannot start or resume one);
    /// - a subagent event while the main session waits for a permission or an answer (Ruling R11).
    private static func isIgnored(_ event: SessionEvent, by existing: Entry?) -> Bool {
        guard let state = existing?.state else { return false }
        if event.kind == .heartbeat, !state.isWorking { return true }
        return event.isFromSubagent && state.isWaiting
    }

    private static func updated(_ existing: Entry?, by event: SessionEvent) -> Entry {
        var entry = existing ?? Entry(
            provider: event.provider, sessionId: event.sessionId, project: event.project,
            state: .idle(since: event.timestamp), lastAction: nil, lastEventAt: event.timestamp
        )
        if !event.project.isEmpty { entry.project = event.project }
        if !isPairedStart(event, of: entry) { entry.state = nextState(from: entry.state, event: event) }
        if case .toolStarted(let name) = event.kind, !name.isEmpty { entry.lastAction = name }
        if let action = event.action, !action.isEmpty { entry.lastAction = action }
        entry.lastEventAt = event.timestamp
        if !event.isFromSubagent { entry.lastToolStart = ClaudePermissionPairing.start(event) }
        if case .waiting(.permission, _) = entry.state {
            entry.permissionWait = ClaudePermissionPairing.permission(event) ?? entry.permissionWait
        } else {
            entry.permissionWait = nil
        }
        return entry
    }

    /// A tool start that is the other line of the permission request the session waits on: the wait stays.
    private static func isPairedStart(_ event: SessionEvent, of entry: Entry) -> Bool {
        guard case .waiting(.permission, _) = entry.state, let wait = entry.permissionWait,
              let start = ClaudePermissionPairing.start(event) else { return false }
        return ClaudePermissionPairing.pairs(permission: wait, start: start)
    }

    /// A permission request stamped before the tool start it pairs with, while that start is still the session's
    /// last event: the session waits from the request's time. Its last-event time stays the start's.
    private static func pairedLatePermission(_ entry: Entry, _ event: SessionEvent) -> Entry? {
        guard entry.state.isWorking, let permission = ClaudePermissionPairing.permission(event),
              let start = entry.lastToolStart, ClaudePermissionPairing.pairs(permission: permission, start: start)
        else { return nil }
        var paired = entry
        paired.state = .waiting(.permission, since: event.timestamp)
        paired.permissionWait = permission
        paired.lastAction = permission.name
        return paired
    }

    private static func nextState(from state: SessionState, event: SessionEvent) -> SessionState {
        switch event.kind {
        case .promptSubmitted, .toolStarted, .heartbeat:
            if case .working = state { return state }
            return .working(since: event.timestamp)
        case .started:
            // Ruling R12: a new (or resumed, cleared) session is not working yet.
            if case .idle = state { return state }
            return .idle(since: event.timestamp)
        case .notification(let reason):
            return waiting(reason, isReminder: event.action == nil, from: state, at: event.timestamp)
        case .stopped:
            if case .ready = state { return state }
            return .ready(since: event.timestamp)
        case .interrupted:
            return .idle(since: event.timestamp)
        case .failed:
            if case .failed = state { return state }
            return .failed(since: event.timestamp)
        case .ended:
            return state   // handled by `apply`: the entry is removed
        }
    }

    /// A question never replaces a wait or a ready answer already shown: after `Stop` it is Claude's "waiting for your
    /// input" reminder, during a permission wait the permission (and its `since`) is what still blocks the session.
    /// A permission notification during any wait is a reminder too (Claude Code repeats a generic "needs your
    /// permission" ~6 s after a question or plan request, with no tool as its action): the wait keeps its reason and
    /// `since`. A permission request that names its tool is a real new wait.
    private static func waiting(_ reason: WaitReason, isReminder: Bool, from state: SessionState, at timestamp: Date) -> SessionState {
        if case .waiting(let current, let since) = state, current == reason || reason == .question || (reason == .permission && isReminder) {
            return .waiting(current, since: since)
        }
        if case .ready = state, reason == .question { return state }
        return .waiting(reason, since: timestamp)
    }

    // MARK: - Reading

    private static func snapshot(of entry: Entry, at now: Date) -> SessionSnapshot? {
        guard let state = effectiveState(of: entry, at: now) else { return nil }
        var snapshot = SessionSnapshot(
            provider: entry.provider, sessionId: entry.sessionId, project: entry.project,
            state: state, lastAction: entry.lastAction
        )
        if state.isIdle {
            switch entry.state {
            case .ready(let since), .failed(let since): snapshot.expiredResultSince = since
            default: break
            }
        }
        return snapshot
    }

    private static func isRetained(_ entry: Entry, at now: Date) -> Bool {
        let silence = now.timeIntervalSince(entry.lastEventAt)
        if entry.state.isWaiting, silence < AppConstants.blockedWaitExpiry { return true }
        return silence <= AppConstants.recentSessionWindow
    }

    private static func effectiveState(of entry: Entry, at now: Date) -> SessionState? {
        guard isRetained(entry, at: now) else { return nil }
        let silence = now.timeIntervalSince(entry.lastEventAt)
        switch entry.state {
        case .ready(let since) where now.timeIntervalSince(since) >= AppConstants.finishedWaitExpiry,
             .failed(let since) where now.timeIntervalSince(since) >= AppConstants.finishedWaitExpiry:
            return .idle(since: since.addingTimeInterval(AppConstants.finishedWaitExpiry))
        case .waiting where silence >= AppConstants.blockedWaitExpiry:
            return .idle(since: entry.lastEventAt.addingTimeInterval(AppConstants.blockedWaitExpiry))
        case .working where silence >= AppConstants.workingIdleExpiry:
            return .idle(since: entry.lastEventAt.addingTimeInterval(AppConstants.workingIdleExpiry))
        default:
            return entry.state
        }
    }
}
