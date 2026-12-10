/// A provider the dashboard cannot read right now, as the overview lists it ("integration problems", design §4).
public struct IntegrationProblem: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// A status the quota card already words (`QuotaCardStatus`): not installed, signed out, unsupported
        /// version, needs setup.
        case status(QuotaCardStatus)
        /// The last read failed (`IntegrationStatus.transientError`), with its short reason.
        case readFailed(String)
    }

    public let provider: Provider
    public let kind: Kind

    public init(provider: Provider, kind: Kind) {
        self.provider = provider
        self.kind = kind
    }
}

/// What the detail shows when it follows no session (design §4): "SYSTEM OPERATIONAL", or "ATTENTION REQUIRED" while
/// a request or a recent error waits (`needsAttention`). Built from the projected state, so a hidden provider is in
/// none of it.
public struct SystemOverview: Equatable, Sendable {
    /// Live sessions blocked on the user (P0) and failed in the last `AppConstants.readyPriorityWindow` (P1), as the
    /// session list groups them.
    public let requests: Int
    public let errors: Int
    /// Live sessions working and with an answer ready, as the session list groups them.
    public let working: Int
    public let ready: Int
    /// The sessions of the "Inactive and ended" group, as its header counts them: idle, not updated, older errors and
    /// ended ones.
    public let inactive: Int
    /// In `Provider` order; empty: "All sources connected".
    public let problems: [IntegrationProblem]
    /// The latest `AppConstants.detailRecentEventCount` state changes of the Activity Stream, newest first (no tool
    /// changes).
    public let recent: [ActivityEvent]

    public init(
        requests: Int, errors: Int, working: Int, ready: Int, inactive: Int, problems: [IntegrationProblem],
        recent: [ActivityEvent]
    ) {
        self.requests = requests
        self.errors = errors
        self.working = working
        self.ready = ready
        self.inactive = inactive
        self.problems = problems
        self.recent = recent
    }

    /// A request or a recent error is waiting: the overview is titled "ATTENTION REQUIRED" and counts them first.
    public var needsAttention: Bool { requests > 0 || errors > 0 }
}
