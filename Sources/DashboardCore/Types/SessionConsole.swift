import Foundation

/// The state a session row and the detail name, always as text as well as colour (Global Constraints): `Working`,
/// `Waiting for answer`, `Waiting for approval`, `Answer ready`, `Idle`, `Error`, `Not updated`.
public enum SessionStatusKind: Equatable, Sendable, CaseIterable {
    case working
    case awaitingAnswer
    case awaitingApproval
    case ready
    case idle
    case failed
    case unknown
}

/// How long a session has been in its state. `observedWaiting`: it was already waiting when first seen, so the
/// duration counts from then ("at least …"), not from the start of the wait.
public enum TimeInState: Equatable, Sendable {
    case inState(String)
    case observedWaiting(String)
}

/// The sessions zone's rows in display order (spec: requests, then recent errors, then ready answers, then work in
/// progress, then the collapsible "Inactive and ended" group). Each group is ordered by
/// `SessionSnapshot.isOrderedBefore`; errors are oldest first.
public struct SessionGroups: Equatable, Sendable {
    /// Blocked on the user (`Waiting for answer` / `Waiting for approval`), oldest first.
    public let requests: [SessionSnapshot]
    /// Failures visible under the selected time filter, oldest first.
    public let errors: [SessionSnapshot]
    public let ready: [SessionSnapshot]
    public let working: [SessionSnapshot]
    /// Idle and unknown sessions still in the selected window, or running background commands.
    public let recent: [SessionSnapshot]
    /// Sessions outside the selected window and every ended process.
    public let inactive: [SessionSnapshot]

    public init(
        requests: [SessionSnapshot], errors: [SessionSnapshot], ready: [SessionSnapshot], working: [SessionSnapshot],
        recent: [SessionSnapshot] = [], inactive: [SessionSnapshot]
    ) {
        self.requests = requests
        self.errors = errors
        self.ready = ready
        self.working = working
        self.recent = recent
        self.inactive = inactive
    }
}

/// What the detail panel's header shows beside its title.
public enum DetailHeader: Equatable, Sendable {
    /// AUTO (`.follow`): the supervising indicator, no button.
    case auto
    /// MANUAL (a pinned session or the overview): the "show most urgent" button, highlighted while `isAlerting`
    /// (a request arrived that the user has not seen, `RequestAttention`).
    case manual(isAlerting: Bool)
    /// The pinned statistics, or no provider visible: nothing.
    case hidden
}

/// One request: a session and the start of its wait. A new wait of the same session is another request.
public struct RequestKey: Hashable, Sendable {
    public let sessionID: SessionSnapshot.ID
    public let since: Date

    public init(sessionID: SessionSnapshot.ID, since: Date) {
        self.sessionID = sessionID
        self.since = since
    }

    public init(_ session: SessionSnapshot) {
        self.init(sessionID: session.id, since: session.state.since)
    }
}
