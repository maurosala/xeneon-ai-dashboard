import Foundation

/// Folds `SessionEvent`s into per-session state and derives time-based expiry at read time.
/// Codable so the engine can save it and restore it after a restart.
public struct SessionStateMachine: Sendable, Codable {
    private struct Entry: Sendable, Codable {
        let provider: Provider
        let sessionId: String
        var project: String
        var state: SessionState
        var lastAction: String?
        var lastEventAt: Date
    }

    private var entries: [SessionSnapshot.ID: Entry] = [:]
    /// When each session ended, so older events delivered late cannot resurrect it.
    private var endedAt: [SessionSnapshot.ID: Date] = [:]

    public init() {}

    public mutating func apply(_ event: SessionEvent) {
        let key = Self.key(for: event)
        if let existing = entries[key], event.timestamp < existing.lastEventAt { return }
        if event.kind == .ended {
            entries[key] = nil
            endedAt[key] = max(event.timestamp, endedAt[key] ?? .distantPast)
        } else {
            if let ended = endedAt[key], event.timestamp < ended { return }
            endedAt[key] = nil
            entries[key] = Self.updated(entries[key], by: event)
        }
        pruneTombstones(before: event.timestamp.addingTimeInterval(-AppConstants.recentSessionWindow))
    }

    private mutating func pruneTombstones(before cutoff: Date) {
        endedAt = endedAt.filter { $0.value >= cutoff }
    }

    public func snapshots(at now: Date) -> [SessionSnapshot] {
        entries.values
            .compactMap { Self.snapshot(of: $0, at: now) }
            .sorted(by: Self.isOrderedBefore)
    }

    // MARK: - Applying events

    private static func key(for event: SessionEvent) -> SessionSnapshot.ID {
        "\(event.provider.rawValue):\(event.sessionId)"
    }

    private static func updated(_ existing: Entry?, by event: SessionEvent) -> Entry {
        var entry = existing ?? Entry(
            provider: event.provider, sessionId: event.sessionId, project: event.project,
            state: .idle(since: event.timestamp), lastAction: nil, lastEventAt: event.timestamp
        )
        if !event.project.isEmpty { entry.project = event.project }
        if Self.isIdlePrompt(event.kind, after: entry.state) {
            entry.lastEventAt = event.timestamp
            return entry
        }
        entry.state = nextState(from: entry.state, event: event)
        entry.lastAction = nextAction(from: entry.lastAction, kind: event.kind)
        entry.lastEventAt = event.timestamp
        return entry
    }

    /// Claude fires a "waiting for your input" question ~60 s after `Stop`: not a new request.
    private static func isIdlePrompt(_ kind: SessionEvent.Kind, after state: SessionState) -> Bool {
        guard case .notification(.question, _) = kind, case .waiting(.finished, _) = state else { return false }
        return true
    }

    private static func nextState(from state: SessionState, event: SessionEvent) -> SessionState {
        switch event.kind {
        case .promptSubmitted, .toolStarted, .started:
            if case .working = state { return state }
            return .working(since: event.timestamp)
        case .notification(let reason, _):
            return waiting(reason, from: state, at: event.timestamp)
        case .stopped:
            return waiting(.finished, from: state, at: event.timestamp)
        case .ended:
            return state
        }
    }

    private static func waiting(_ reason: WaitReason, from state: SessionState, at timestamp: Date) -> SessionState {
        if case .waiting(reason, let since) = state { return .waiting(reason, since: since) }
        return .waiting(reason, since: timestamp)
    }

    private static func nextAction(from action: String?, kind: SessionEvent.Kind) -> String? {
        switch kind {
        case .toolStarted(let name): return name
        case .notification(_, let message): return message ?? action
        default: return action
        }
    }

    // MARK: - Reading

    private static func snapshot(of entry: Entry, at now: Date) -> SessionSnapshot? {
        guard let state = effectiveState(of: entry, at: now) else { return nil }
        return SessionSnapshot(
            provider: entry.provider, sessionId: entry.sessionId, project: entry.project,
            state: state, lastAction: entry.lastAction
        )
    }

    private static func effectiveState(of entry: Entry, at now: Date) -> SessionState? {
        if case .waiting(let reason, _) = entry.state, reason != .finished { return entry.state }
        guard now.timeIntervalSince(entry.lastEventAt) <= AppConstants.recentSessionWindow else { return nil }
        switch entry.state {
        case .waiting(_, let since) where now.timeIntervalSince(since) >= AppConstants.finishedWaitExpiry:
            return .idle(since: since.addingTimeInterval(AppConstants.finishedWaitExpiry))
        case .working where now.timeIntervalSince(entry.lastEventAt) >= AppConstants.workingIdleExpiry:
            return .idle(since: entry.lastEventAt.addingTimeInterval(AppConstants.workingIdleExpiry))
        default:
            return entry.state
        }
    }

    // MARK: - Ordering

    private static func isOrderedBefore(_ lhs: SessionSnapshot, _ rhs: SessionSnapshot) -> Bool {
        let (lRank, lDate) = sortKey(lhs.state)
        let (rRank, rDate) = sortKey(rhs.state)
        if lRank != rRank { return lRank < rRank }
        if lDate != rDate { return lRank == 0 ? lDate < rDate : lDate > rDate }
        return lhs.id < rhs.id
    }

    private static func sortKey(_ state: SessionState) -> (rank: Int, since: Date) {
        switch state {
        case .waiting(_, let since): return (0, since)
        case .working(let since): return (1, since)
        case .idle(let since): return (2, since)
        }
    }
}
