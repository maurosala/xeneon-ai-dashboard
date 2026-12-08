import Foundation

public enum WaitReason: String, Codable, Sendable {
    case permission
    case question
    case finished
}

public enum SessionState: Equatable, Sendable, Codable {
    case waiting(WaitReason, since: Date)
    case working(since: Date)
    case idle(since: Date)
}

public struct SessionEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case promptSubmitted
        case toolStarted(String)
        /// Sign of life during a turn (Codex `token_count`): keeps a working session working, changes nothing else.
        case heartbeat
        case notification(WaitReason)
        case stopped
        case started
        case ended
    }

    public let provider: Provider
    public let sessionId: String
    public let project: String
    public let timestamp: Date
    public let kind: Kind
    /// Emitted by a subagent of the session (hook payload with a non-empty `agent_id`): it never ends a
    /// permission/question wait of the main session (Ruling R11).
    public let isFromSubagent: Bool

    public init(
        provider: Provider, sessionId: String, project: String, timestamp: Date, kind: Kind, isFromSubagent: Bool = false
    ) {
        self.provider = provider
        self.sessionId = sessionId
        self.project = project
        self.timestamp = timestamp
        self.kind = kind
        self.isFromSubagent = isFromSubagent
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

extension SessionState {
    /// When the session entered its current state.
    public var since: Date {
        switch self {
        case .waiting(_, let since), .working(let since), .idle(let since): since
        }
    }

    public var isWaiting: Bool {
        if case .waiting = self { true } else { false }
    }

    public var isWorking: Bool {
        if case .working = self { true } else { false }
    }

    public var isIdle: Bool {
        if case .idle = self { true } else { false }
    }

    /// Waiting for a permission or an answer: the session is blocked on the user (not merely finished).
    public var isBlockedOnUser: Bool {
        if case .waiting(let reason, _) = self { reason != .finished } else { false }
    }
}

/// Which sessions a list shows: the single-column layout splits waiting sessions from the rest.
public enum SessionFilter: Equatable, Sendable {
    case all
    case waiting
    case notWaiting

    public func includes(_ state: SessionState) -> Bool {
        switch self {
        case .all: true
        case .waiting: state.isWaiting
        case .notWaiting: !state.isWaiting
        }
    }
}

/// One count in the header of a session list.
public struct SessionCount: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case waiting
        case working
        case idle
    }

    public let kind: Kind
    public let value: Int

    public init(_ kind: Kind, _ value: Int) {
        self.kind = kind
        self.value = value
    }
}
