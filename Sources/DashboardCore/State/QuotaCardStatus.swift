/// The line a quota card shows under the provider name when its integration cannot give a reading. Pure.
///
/// - `.ready`, `.disabled` and `.transientError` have no line: the stale rules handle them (a failing read keeps the
///   last reading, which ages into "dati datati").
/// - Every other status has its line whether or not an old reading exists. Ruling R3: a missing CLI or a sign-in
///   does not make a reading wrong, so `.notInstalled` and `.loginRequired` keep it, with the line under it (a fresh
///   Anthropic reading shows even when no `claude` binary is found); `.unsupportedVersion`, `.quotaNotApplicable`
///   and `.needsSetup` replace it.
public enum QuotaCardStatus: Equatable, Sendable {
    case notInstalled
    case loginRequired
    case unsupportedVersion
    case quotaNotApplicable
    case needsSetup

    public static func make(status: IntegrationStatus) -> QuotaCardStatus? {
        switch status {
        case .ready, .disabled, .transientError: nil
        case .notInstalled: .notInstalled
        case .loginRequired: .loginRequired
        case .unsupportedVersion: .unsupportedVersion
        case .quotaNotApplicable: .quotaNotApplicable
        case .needsSetup: .needsSetup
        }
    }

    /// Whether the card still draws its reading above this line: only when there is one, and only for a status that
    /// leaves it valid (Ruling R3).
    public func keepsReading(hasReading: Bool) -> Bool {
        hasReading && (self == .notInstalled || self == .loginRequired)
    }

    /// Whether a card under `integration` draws its readout: always without a status line, otherwise as
    /// `keepsReading` says.
    public static func showsReadout(integration: IntegrationStatus?, hasReading: Bool) -> Bool {
        guard let status = integration.flatMap(make) else { return true }
        return status.keepsReading(hasReading: hasReading)
    }
}
