import Foundation

/// What happened to a session, as one line of the Activity Stream (design §3). Privacy: the only text it carries is a
/// tool name; a failure keeps its `StopFailureKind` category, never the failure text.
public enum ActivityKind: Hashable, Sendable {
    /// Waits for an authorization: permission, sandbox, plan (`WaitReason.isApproval`). `tool` is the tool that asks,
    /// when known.
    case needsApproval(WaitReason, tool: String?)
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

    /// The row title, as the session list titles it: the session's title while it exists (`session`), else the
    /// event's project, else the list's fallback from the id in `sessionKey` ("Conversation 8b9c0d").
    public func title(session: SessionSnapshot?) -> String {
        if let session { return session.title }
        if !project.trimmingCharacters(in: .whitespaces).isEmpty { return project }
        let prefix = "\(provider.rawValue):"
        let sessionId = sessionKey.hasPrefix(prefix) ? String(sessionKey.dropFirst(prefix.count)) : sessionKey
        return SessionSnapshot.fallbackTitle(sessionId: sessionId)
    }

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

    /// The kind as an event's identity: a failure without its category and an approval without its tool (the replay
    /// and the `claude agents` merge may not know them), every other kind as it is.
    var identity: ActivityKind {
        switch self {
        case .failed: .failed(nil)
        case .needsApproval(let reason, _): .needsApproval(reason, tool: nil)
        default: self
        }
    }

    /// Whether `self` holds less than `other`, an event of the same identity: a failure without its category, an
    /// approval without its tool.
    var isLessSpecific: Bool {
        switch self {
        case .failed(let failure): failure == nil
        case .needsApproval(_, let tool): tool == nil
        default: false
        }
    }

    /// The line a session entering `state` gives; nil for `.unknown`, which says nothing.
    init?(entering state: SessionState, failure: StopFailureKind?, tool: String? = nil) {
        switch state {
        case .waiting(let reason, _):
            self = reason.isApproval ? .needsApproval(reason, tool: tool.flatMap { $0.isEmpty ? nil : $0 }) : .needsAnswer(reason)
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

/// The colour family of a ticker item: the state the event entered (`ActivityLine.tickerItems`).
public enum TickerTone: Equatable, Sendable {
    case working, needsYou, ready, error, quiet
}

/// One item of the ticker: "14:05 // CLAUDE NEEDS YOU", or a count ("2 WORKING") without time and provider when no
/// event is primary. The view draws the time and the separators muted, the provider and the word in the tone.
public struct TickerItem: Equatable, Sendable {
    public let time: String?
    public let provider: String?
    public let word: String
    public let tone: TickerTone

    public init(time: String?, provider: String?, word: String, tone: TickerTone) {
        self.time = time
        self.provider = provider
        self.word = word
        self.tone = tone
    }

    /// "CLAUDE NEEDS YOU", or the count alone: what follows the time.
    public var label: String {
        provider.map { "\($0) \(word)" } ?? word
    }
}
