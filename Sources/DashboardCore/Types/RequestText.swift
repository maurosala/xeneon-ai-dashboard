import Foundation

/// The content of a request a session waits on, or of the error that stopped it. It lives in memory only; it is
/// `Codable` just to cross the relay's socket (`PendingRequestStore` is not, and nothing saves it).
public struct RequestText: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case question, plan, permission, notification, failure
    }

    public let provider: Provider
    public let sessionId: String
    public let observedAt: Date
    public let kind: Kind
    public let toolName: String?
    /// `.question` only.
    public let questions: [RequestQuestion]
    /// The plan, the tool-input summary, the notification message or the failure details.
    public let text: String?
    /// `.failure` only.
    public let failure: StopFailureKind?

    public var sessionKey: SessionSnapshot.ID { "\(provider.rawValue):\(sessionId)" }

    public init(
        provider: Provider, sessionId: String, observedAt: Date, kind: Kind, toolName: String? = nil,
        questions: [RequestQuestion] = [], text: String? = nil, failure: StopFailureKind? = nil
    ) {
        self.provider = provider
        self.sessionId = sessionId
        self.observedAt = observedAt
        self.kind = kind
        self.toolName = toolName
        self.questions = questions
        self.text = text
        self.failure = failure
    }
}

public struct RequestQuestion: Codable, Equatable, Sendable {
    public let header: String?
    public let question: String
    public let options: [String]
    public let multiSelect: Bool

    public init(header: String?, question: String, options: [String], multiSelect: Bool) {
        self.header = header
        self.question = question
        self.options = options
        self.multiSelect = multiSelect
    }
}

/// The `error` category of a `StopFailure` hook. A value Claude Code adds later decodes as `.unknown`.
public enum StopFailureKind: String, Codable, Sendable, CaseIterable {
    case rateLimit = "rate_limit"
    case authenticationFailed = "authentication_failed"
    case oauthOrgNotAllowed = "oauth_org_not_allowed"
    case accountOnHold = "account_on_hold"
    case billingError = "billing_error"
    case invalidRequest = "invalid_request"
    case modelNotFound = "model_not_found"
    case serverError = "server_error"
    case maxOutputTokens = "max_output_tokens"
    case cloudCredentialError = "cloud_credential_error"
    case unknown

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = StopFailureKind(rawValue: raw) ?? .unknown
    }
}
