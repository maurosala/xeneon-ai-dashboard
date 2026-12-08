import Foundation

/// When to ask Anthropic for the limits: not without a valid credential, not again with a token that was rejected
/// until Claude Code renews it, and slower after failures (doubling up to a cap, back to normal after a success).
public struct UsagePollSchedule: Sendable {
    private var delay = AppConstants.usagePollInterval
    /// `expiresAt` of the credential the endpoint answered 401/403 to.
    private var rejectedExpiry: Date?

    public init() {}

    public var nextDelay: TimeInterval { delay }

    public func shouldRequest(credential: ClaudeCredential?, now: Date) -> Bool {
        guard let credential, credential.expiresAt > now else { return false }
        return credential.expiresAt != rejectedExpiry
    }

    public mutating func record(_ outcome: UsageFetchOutcome, credential: ClaudeCredential) {
        switch outcome {
        case .limits:
            delay = AppConstants.usagePollInterval
            rejectedExpiry = nil
        case .unauthorized:
            rejectedExpiry = credential.expiresAt
        case .retryLater, .failed:
            delay = min(delay * 2, AppConstants.usagePollMaxBackoff)
        }
    }
}
