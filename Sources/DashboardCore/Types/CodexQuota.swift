/// One Codex quota read through the app-server (`CodexQuotaService`), as `DashboardEngine.applyCodexQuota` folds it.
public enum CodexQuotaOutcome: Equatable, Sendable {
    /// No `codex` executable found.
    case binaryMissing
    /// An account without subscription quotas (signed out, API key, another provider): nothing more to read. Also a
    /// ChatGPT account whose rate limits decoded with no five-hour or weekly window to show: ready, no new reading.
    case account(CodexAccountState)
    /// A reading of the `codex` bucket, source `codexAppServer`.
    case limits(ProviderLimits)
    /// The read failed; the last reading stays.
    case failure(CodexAppServerError)

    /// The Codex integration status it reports (Global Constraints). Only an undecodable result is an unsupported
    /// version; every other failure is transient, so the last reading stays and goes stale ("dati datati").
    public var integrationStatus: IntegrationStatus {
        switch self {
        case .binaryMissing: .notInstalled
        case .limits, .account(.chatgpt): .ready
        case .account(.signedOut): .loginRequired
        case .account(.apiKey), .account(.otherProvider): .quotaNotApplicable
        case .failure(.unsupportedFormat): .unsupportedVersion
        case .failure(let error): .transientError(ErrorText.short(error))
        }
    }
}
