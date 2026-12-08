import Foundation

/// Claude Code's OAuth access token and its expiry. The token is a secret: `description` never prints it.
public struct ClaudeCredential: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let accessToken: String
    public let expiresAt: Date

    public init(accessToken: String, expiresAt: Date) {
        self.accessToken = accessToken
        self.expiresAt = expiresAt
    }

    public var description: String { "ClaudeCredential(expiresAt: \(expiresAt))" }
    public var debugDescription: String { description }
    /// Only the expiry: `dump` and `String(reflecting:)` never reach the token.
    public var customMirror: Mirror { Mirror(self, children: ["expiresAt": expiresAt]) }
}

/// Result of one request to the Anthropic usage endpoint.
public enum UsageFetchOutcome: Sendable, Equatable {
    case limits(ProviderLimits)
    /// HTTP 401/403: the token is no longer valid.
    case unauthorized
    /// HTTP 429, with the `Retry-After` seconds when the server sent a usable value.
    case rateLimited(retryAfter: TimeInterval?)
    /// HTTP 5xx or a network error: try again later, with backoff.
    case retryLater
    /// Anything else: unexpected status (a redirect included), body or host.
    case failed
}
