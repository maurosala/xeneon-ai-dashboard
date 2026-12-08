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
    /// is found, and every `claude agents` read reports its outcome); Codex is ready once any data of it is known,
    /// otherwise it has no status until the app-server service reports one (Ruling R4: no "Codex non trovato" before
    /// the first read; its card shows "nessuna lettura"); Antigravity needs setup in phase 1.
    public static func defaults(codexHasData: Bool) -> [Provider: IntegrationStatus] {
        var statuses: [Provider: IntegrationStatus] = [.claude: .ready, .antigravity: .needsSetup]
        if codexHasData { statuses[.codex] = .ready }
        return statuses
    }
}
