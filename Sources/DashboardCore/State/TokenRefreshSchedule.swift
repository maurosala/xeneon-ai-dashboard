import Foundation

/// When the usage poll may try to renew the Claude Code token again (pure; the loop passes the time).
///
/// - A refused renewal (`rejected`) is not tried again for that credential, identified by its expiry, until the item
///   changes (the user logs in again with `claude`), not even after a wake.
/// - Any other failure (`cannotSave` included): no new attempt for `claudeTokenRefreshBackoff`, except after a wake.
/// - A renewal clears both.
public struct TokenRefreshSchedule: Sendable {
    public enum Decision: Equatable, Sendable {
        case renew
        /// Not now: the outcome of the last attempt still stands.
        case hold(TokenRenewalOutcome)
    }

    private var rejectedExpiry: Date?
    private var retryAt: Date?
    private var lastFailure: TokenRenewalOutcome?

    public init() {}

    public func decision(for credential: ClaudeCredential, now: Date) -> Decision {
        if credential.expiresAt == rejectedExpiry { return .hold(.rejected) }
        if let retryAt, let lastFailure, now < retryAt { return .hold(lastFailure) }
        return .renew
    }

    /// `credential`: the one the poll read before renewing; its expiry marks a refusal.
    public mutating func record(_ outcome: TokenRenewalOutcome, credential: ClaudeCredential, now: Date) {
        switch outcome {
        case .renewed, .renewedUnsaved:
            rejectedExpiry = nil
            retryAt = nil
            lastFailure = nil
        case .rejected:
            rejectedExpiry = credential.expiresAt
            retryAt = nil
            lastFailure = .rejected
        case .offline, .failed, .cannotSave:
            retryAt = now.addingTimeInterval(AppConstants.claudeTokenRefreshBackoff)
            lastFailure = outcome
        }
    }

    /// After a wake from sleep: the back-off ends (a refusal stays).
    public mutating func wake() {
        retryAt = nil
    }
}
