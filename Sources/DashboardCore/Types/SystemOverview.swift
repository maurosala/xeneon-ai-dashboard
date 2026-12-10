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

/// "SYSTEM OPERATIONAL": what the detail shows when nothing needs attention (design §4). Built from the projected
/// state, so a hidden provider is in none of it.
public struct SystemOverview: Equatable, Sendable {
    /// Live sessions working and with an answer ready, as the session list groups them.
    public let working: Int
    public let ready: Int
    /// Live sessions of the "Inactive and ended" group: idle, not updated, older errors. Ended ones are not counted.
    public let inactive: Int
    /// In `Provider` order; empty: "All sources connected".
    public let problems: [IntegrationProblem]
    /// The latest `AppConstants.detailRecentEventCount` events of the Activity Stream, newest first.
    public let recent: [ActivityEvent]

    public init(working: Int, ready: Int, inactive: Int, problems: [IntegrationProblem], recent: [ActivityEvent]) {
        self.working = working
        self.ready = ready
        self.inactive = inactive
        self.problems = problems
        self.recent = recent
    }
}
