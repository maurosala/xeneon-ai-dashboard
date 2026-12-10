import Foundation

/// What happened to a session, as one line of the Activity Stream (design §3). Privacy: the only text it carries is a
/// tool name; a failure keeps its `StopFailureKind` category, never the failure text.
public enum ActivityKind: Hashable, Sendable {
    /// Waits for an authorization: permission, sandbox, plan (`WaitReason.isApproval`).
    case needsApproval(WaitReason)
    /// Waits for an answer: question, dialog.
    case needsAnswer(WaitReason)
    case answerReady
    case startedWorking
    /// The tool the working session runs now (secondary line).
    case toolChanged(String)
    case failed(StopFailureKind?)
    case idle
    case ended
}

/// How much an activity line asks for the user's eye.
public enum ActivityAttention: Equatable, Sendable {
    case high
    case medium
    case low
}

/// Where the state change was observed: ingested events (hooks of the three providers, session logs) or the
/// `claude agents` merge. Codex app-server and Antigravity CLI give titles and quotas only, never states.
public enum ActivitySource: Equatable, Sendable {
    case hooks
    case claudeAgents
}

/// One line of the Activity Stream. In memory only (`ActivityLog`): never saved.
public struct ActivityEvent: Equatable, Sendable, Identifiable {
    /// Unique within an `ActivityLog`, which skips an event equal on these three to one it holds. `kind` is
    /// `ActivityKind.identity`: a failure is one event whether its category is known or not (the replay never knows
    /// it), so the row keeps its identity when the category arrives.
    public struct ID: Hashable, Sendable {
        public let sessionKey: SessionSnapshot.ID
        public let kind: ActivityKind
        public let at: Date
    }

    public let at: Date
    public let provider: Provider
    public let sessionKey: SessionSnapshot.ID
    public let project: String
    public let kind: ActivityKind
    public let attention: ActivityAttention
    public let source: ActivitySource

    public init(at: Date, provider: Provider, sessionKey: SessionSnapshot.ID, project: String, kind: ActivityKind,
                source: ActivitySource) {
        self.at = at
        self.provider = provider
        self.sessionKey = sessionKey
        self.project = project
        self.kind = kind
        attention = kind.attention
        self.source = source
    }

    public var id: ID { ID(sessionKey: sessionKey, kind: kind.identity, at: at) }

    /// A state change; a tool change is a secondary line.
    public var isPrimary: Bool {
        if case .toolChanged = kind { false } else { true }
    }
}

extension ActivityKind {
    /// High for requests and failures, medium for a ready answer or a session starting to work, low otherwise.
    public var attention: ActivityAttention {
        switch self {
        case .needsApproval, .needsAnswer, .failed: .high
        case .answerReady, .startedWorking: .medium
        case .toolChanged, .idle, .ended: .low
        }
    }

    /// The kind as an event's identity: a failure without its category, every other kind as it is.
    var identity: ActivityKind {
        if case .failed = self { .failed(nil) } else { self }
    }

    /// The line a session entering `state` gives; nil for `.unknown`, which says nothing.
    init?(entering state: SessionState, failure: StopFailureKind?) {
        switch state {
        case .waiting(let reason, _): self = reason.isApproval ? .needsApproval(reason) : .needsAnswer(reason)
        case .working: self = .startedWorking
        case .ready: self = .answerReady
        case .idle: self = .idle
        case .failed: self = .failed(failure)
        case .unknown: return nil
        }
    }
}

extension ActivitySource {
    /// The source's label in the Activity Stream.
    public var label: String {
        switch self {
        case .hooks: ActivityCopy.hooksSource
        case .claudeAgents: ActivityCopy.claudeAgentsSource
        }
    }
}
