/// The line a quota card shows under the provider name when its integration cannot give a reading. Pure.
///
/// - `.ready`, `.disabled` and `.transientError` have no line: the stale rules handle them (a failing read keeps the
///   last reading, which ages into "dati datati").
/// - Every other status has its line whether or not an old reading exists, and the line replaces that reading;
///   only `.loginRequired` keeps it, with the line beside it (`showsReading`).
public enum QuotaCardStatus: Equatable, Sendable {
    case notInstalled
    case loginRequired
    case unsupportedVersion
    case quotaNotApplicable
    case needsSetup

    /// `hasReading` never changes the line: a status is shown even over an old reading (see `showsReading`).
    public static func make(status: IntegrationStatus, hasReading: Bool) -> QuotaCardStatus? {
        switch status {
        case .ready, .disabled, .transientError: nil
        case .notInstalled: .notInstalled
        case .loginRequired: .loginRequired
        case .unsupportedVersion: .unsupportedVersion
        case .quotaNotApplicable: .quotaNotApplicable
        case .needsSetup: .needsSetup
        }
    }

    /// Whether the card draws its reading: there is one, and the status has no line or asks only to sign in.
    public static func showsReading(status: IntegrationStatus?, hasReading: Bool) -> Bool {
        guard hasReading else { return false }
        guard let status, let line = make(status: status, hasReading: hasReading) else { return true }
        return line == .loginRequired
    }
}
