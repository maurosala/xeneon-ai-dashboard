import Foundation

/// When to ask Anthropic for the limits: not without a valid credential, not again with a token that was rejected
/// until it is renewed (by Claude Code or `ClaudeTokenRenewer`), and slower after failures (doubling up to a cap,
/// back to normal after a success).
/// A 429 with `Retry-After` waits that long instead, kept within [poll interval, cap].
public struct UsagePollSchedule: Sendable {
    private var delay = AppConstants.usagePollInterval
    /// `expiresAt` of the credential the endpoint answered 401/403 to.
    private var rejectedExpiry: Date?

    public init() {}

    public var nextDelay: TimeInterval { delay }

    /// Slower than normal after a failure or a 429: extra requests (a turn that ended) would defeat the backoff.
    public var isBackingOff: Bool { delay > AppConstants.usagePollInterval }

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
        case .rateLimited(let retryAfter?):
            delay = min(max(retryAfter, AppConstants.usagePollInterval), AppConstants.usagePollMaxBackoff)
        case .rateLimited(nil), .retryLater, .failed:
            delay = min(delay * AppConstants.usagePollBackoffFactor, AppConstants.usagePollMaxBackoff)
        }
    }
}
