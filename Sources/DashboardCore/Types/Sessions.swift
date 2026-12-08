import Foundation

public enum WaitReason: String, Codable, Sendable {
    case permission
    case question
    case finished
}

public enum SessionState: Equatable, Sendable {
    case waiting(WaitReason, since: Date)
    case working(since: Date)
    case idle(since: Date)
}

public struct SessionEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case promptSubmitted
        case toolStarted(String)
        case notification(WaitReason, message: String?)
        case stopped
        case started
        case ended
    }

    public let provider: Provider
    public let sessionId: String
    public let project: String
    public let timestamp: Date
    public let kind: Kind

    public init(provider: Provider, sessionId: String, project: String, timestamp: Date, kind: Kind) {
        self.provider = provider
        self.sessionId = sessionId
        self.project = project
        self.timestamp = timestamp
        self.kind = kind
    }
}

public struct SessionSnapshot: Equatable, Identifiable, Sendable {
    public let provider: Provider
    public let sessionId: String
    public let project: String
    public let state: SessionState
    public let lastAction: String?

    public var id: String { "\(provider.rawValue):\(sessionId)" }

    public init(provider: Provider, sessionId: String, project: String, state: SessionState, lastAction: String?) {
        self.provider = provider
        self.sessionId = sessionId
        self.project = project
        self.state = state
        self.lastAction = lastAction
    }
}
