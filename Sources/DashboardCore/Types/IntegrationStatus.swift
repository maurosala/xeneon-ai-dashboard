/// Whether the dashboard can read a provider, and if not, why.
public enum IntegrationStatus: Equatable, Sendable {
    case ready
    case needsSetup
    case loginRequired
    case unsupportedVersion
    case notInstalled
    /// An API-key, Bedrock or GCP account: it has no subscription quota to read.
    case quotaNotApplicable
    /// The last read failed; the text is a short reason.
    case transientError(String)
    case disabled
}

extension IntegrationStatus {
    /// Statuses before any explicit report: Claude is assumed readable (the app reports `notInstalled` when no binary
    /// is found, and every `claude agents` read reports its outcome). Codex and Antigravity are ready once any data of
    /// theirs is known (`providersWithData`), otherwise they have no status until their quota service reports one
    /// (Ruling R4, extended to Antigravity by T3-a: no "Codex non trovato" and no "Da configurare" before the first
    /// read, and a saved reading shows at launch). `.needsSetup` comes only from an explicit report.
    public static func defaults(providersWithData: Set<Provider>) -> [Provider: IntegrationStatus] {
        var statuses: [Provider: IntegrationStatus] = [.claude: .ready]
        for provider in [Provider.codex, .antigravity] where providersWithData.contains(provider) {
            statuses[provider] = .ready
        }
        return statuses
    }
}
