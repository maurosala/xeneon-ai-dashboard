/// One Antigravity quota read through `agy usage --json` (`AntigravityQuotaService`), as the engine folds it.
public enum AntigravityQuotaOutcome: Equatable, Sendable {
    /// No `agy` executable found.
    case binaryMissing
    /// `agy` older than `AntigravityCLIKeys.minimumVersion` (the text is the version found).
    case outdated(String)
    /// Decodable output with no window to show: ready, no new reading.
    case nothingToShow
    /// A reading, source `antigravityCLI`.
    case limits(ProviderLimits)
    /// The read failed; the last reading stays.
    case failure(AntigravityCLIError)

    /// The Antigravity integration status it reports (Global Constraints). Only an undecodable output or an old
    /// version is unsupported; every other failure is transient, so the last reading stays and goes stale.
    public var integrationStatus: IntegrationStatus {
        switch self {
        case .binaryMissing: .notInstalled
        case .outdated, .failure(.unsupportedFormat): .unsupportedVersion
        case .nothingToShow, .limits: .ready
        case .failure(let error): .transientError(ErrorText.short(error))
        }
    }
}
