import Foundation

/// The request texts the app holds in memory, one per session, and when each session last resolved one. Never
/// `Codable`: request text never reaches a file. `DashboardEngine` feeds it with the relay's socket texts
/// (`insert`) and the session events (`apply`).
public struct PendingRequestStore: Equatable, Sendable {
    private var requests: [SessionSnapshot.ID: RequestText] = [:]
    /// The last event that resolved the session's request; a text observed before it is stale, unless it is the
    /// permission request that event pairs with (`ClaudePermissionPairing`).
    private var resolvedBy: [SessionSnapshot.ID: SessionEvent] = [:]

    public init() {}

    public var count: Int { requests.count }

    public mutating func insert(_ request: RequestText) {
        let key = request.sessionKey
        if let resolved = resolvedBy[key],
           request.kind.isDroppedBy(resolvedAt: resolved.timestamp, observedAt: request.observedAt),
           !ClaudePermissionPairing.pairs(request, start: resolved) {
            return
        }
        if let current = requests[key] {
            // An out-of-order arrival never replaces a newer text, and a notification never replaces a real request.
            if request.observedAt < current.observedAt { return }
            if request.kind == .notification, current.kind != .notification { return }
        }
        requests[key] = request
    }

    /// A main-session event that moves the session past its request removes the text (Ruling R11: a subagent's
    /// never does). Claude's tool start paired with the permission request shown is not past it.
    public mutating func apply(_ event: SessionEvent) {
        guard !event.isFromSubagent, event.kind.resolvesRequest else { return }
        let key = event.sessionKey
        if let request = requests[key], event.timestamp > request.observedAt,
           !(event.kind == .failed && request.kind == .failure),
           !ClaudePermissionPairing.pairs(request, start: event) {
            requests[key] = nil
        }
        if event.timestamp >= resolvedBy[key]?.timestamp ?? .distantPast { resolvedBy[key] = event }
    }

    public mutating func prune(at now: Date) {
        requests = requests.filter { now.timeIntervalSince($0.value.observedAt) < $0.value.kind.expiry }
        resolvedBy = resolvedBy.filter { now.timeIntervalSince($0.value.timestamp) < AppConstants.recentSessionWindow }
        let excess = requests.count - AppConstants.pendingRequestCap
        if excess > 0 {
            for key in requests.sorted(by: { ($0.value.observedAt, $0.key) < ($1.value.observedAt, $1.key) }).prefix(excess).map(\.key) {
                requests[key] = nil
            }
        }
    }

    /// The category of the failure text held for the session, if any: the only part of it an activity event keeps.
    func failure(for key: SessionSnapshot.ID) -> StopFailureKind? {
        guard let request = requests[key], request.kind == .failure else { return nil }
        return request.failure
    }

    /// The text to show for each session: a request while it waits, a failure while it is failed.
    public func shown(for sessions: [SessionSnapshot]) -> [SessionSnapshot.ID: RequestText] {
        var shown: [SessionSnapshot.ID: RequestText] = [:]
        for session in sessions {
            guard let request = requests[session.id] else { continue }
            if request.kind == .failure ? session.state.isFailed : session.state.isWaiting { shown[session.id] = request }
        }
        return shown
    }
}

private extension RequestText.Kind {
    /// A text observed at or before the time its session last resolved is stale. A failure is the exception at the
    /// same instant: `StopFailure` records the `.failed` event that resolves, and the failure text, at one time.
    func isDroppedBy(resolvedAt: Date, observedAt: Date) -> Bool {
        self == .failure ? observedAt < resolvedAt : observedAt <= resolvedAt
    }

    var expiry: TimeInterval { self == .failure ? AppConstants.finishedWaitExpiry : AppConstants.blockedWaitExpiry }
}

private extension SessionEvent.Kind {
    var resolvesRequest: Bool {
        switch self {
        case .promptSubmitted, .toolStarted, .stopped, .interrupted, .failed, .started, .ended: true
        case .heartbeat, .notification: false
        }
    }
}

private extension SessionState {
    var isFailed: Bool {
        if case .failed = self { true } else { false }
    }
}
