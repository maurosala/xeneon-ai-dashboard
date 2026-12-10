import Foundation

/// Claude Code's OAuth access token and its expiry. The token is a secret: `description` never prints it.
public struct ClaudeCredential: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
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

/// What the Anthropic limits poll last did, for the menu status.
public enum UsagePollStatus: Equatable, Sendable {
    case waiting                  // not polled yet
    case updated(at: Date)
    case tokenMissing
    case tokenExpired
    /// The token endpoint refused the renewal (`invalid_grant` and alike): log in again with `claude`.
    case refreshRejected
    /// The renewed token could not be written back (found before asking for it): nothing was renewed.
    case cannotSave
    /// Limits updated with a renewed token that is only in memory (it could not be saved to the Keychain).
    case tokenUnsaved(updatedAt: Date)
    case unauthorized
    case unrecognized
    case offline
    case disabled

    /// When the limits were stored, for a status that reports a stored answer.
    public var successDate: Date? {
        switch self {
        case .updated(let date), .tokenUnsaved(let date): date
        default: nil
        }
    }

    /// The last successful update to show next to this status: none while the status itself is an update; its own
    /// time under the unsaved-token warning.
    public func lastUpdateToShow(lastSuccess: Date?) -> Date? {
        switch self {
        case .updated: nil
        case .tokenUnsaved(let date): date
        default: lastSuccess
        }
    }

    /// Time of the newest stored answer, for the telemetry line ("ANTHROPIC 15:47"): the update itself while the
    /// status is one, otherwise the last success the menu shows. `nil` while the poll is disabled.
    public func latestUpdate(lastSuccess: Date?) -> Date? {
        switch self {
        case .disabled: nil
        case .updated(let date), .tokenUnsaved(let date): date
        default: lastUpdateToShow(lastSuccess: lastSuccess)
        }
    }
}

/// When the limits were last updated, relative to now: "09:05" today, yesterday, or on "30/11".
public struct UsageUpdateStamp: Equatable, Sendable {
    public enum Day: Equatable, Sendable {
        case today
        case yesterday
        /// Older: day and month, "dd/MM".
        case date(String)
    }

    public let day: Day
    /// 24-hour "HH:mm".
    public let time: String

    public init(day: Day, time: String) {
        self.day = day
        self.time = time
    }
}
