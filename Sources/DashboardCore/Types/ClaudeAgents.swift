import Foundation

/// `status` of an interactive session in `claude agents --json`. Raw values are the CLI's.
public enum ClaudeAgentStatus: String, Equatable, Sendable {
    case busy
    case waiting
    case idle
    case unknown
}

/// `state` of a background session in `claude agents --json`. Raw values are the CLI's.
public enum ClaudeAgentTaskState: String, Equatable, Sendable {
    case working
    case blocked
    case done
    case failed
    case stopped
    case unknown
}

/// `waitingFor` of a waiting session in `claude agents --json`. Raw values are the CLI's.
public enum ClaudeAgentWaitingFor: String, Equatable, Sendable {
    case permissionPrompt = "permission prompt"
    case sandboxRequest = "sandbox request"
    case workerRequest = "worker request"
    case inputNeeded = "input needed"
    case dialogOpen = "dialog open"
    case unknown
}

/// One element of the `claude agents --json --all` array. Every field is optional: missing or mistyped fields are nil.
public struct ClaudeAgentEntry: Equatable, Sendable {
    public var pid: Int32?
    public var cwd: String?
    /// "interactive" or "background" (kept as text: nothing depends on it yet).
    public var kind: String?
    public var startedAt: Date?
    public var sessionId: String?
    public var name: String?
    public var status: ClaudeAgentStatus?
    public var state: ClaudeAgentTaskState?
    /// Identifier of a background session.
    public var id: String?
    public var waitingFor: ClaudeAgentWaitingFor?
    /// Not in the JSON: a Bash tool command of the session still runs (`ClaudeBackgroundCommandProbe.annotate`).
    public var hasBackgroundCommand = false

    public init(
        pid: Int32? = nil, cwd: String? = nil, kind: String? = nil, startedAt: Date? = nil, sessionId: String? = nil,
        name: String? = nil, status: ClaudeAgentStatus? = nil, state: ClaudeAgentTaskState? = nil, id: String? = nil,
        waitingFor: ClaudeAgentWaitingFor? = nil
    ) {
        self.pid = pid
        self.cwd = cwd
        self.kind = kind
        self.startedAt = startedAt
        self.sessionId = sessionId
        self.name = name
        self.status = status
        self.state = state
        self.id = id
        self.waitingFor = waitingFor
    }
}

/// The saved `claude agents` view (`claude-agents.json`, next to `sessions.json`), so it survives a restart.
/// A file with another `version` is ignored.
struct ClaudeAgentsRecord: Codable, Equatable, Sendable {
    var version = AppConstants.claudeAgentsStateVersion
    /// Keyed by `ClaudeAgentsReconciler` identity.
    var sessions: [String: SessionSnapshot] = [:]
    /// When the last valid output was read, as of the last save (saves happen only when `sessions` change).
    var lastReceivedAt: Date?
}

/// One poll of `claude agents`: no binary found, or the outcome of a read.
public enum ClaudeAgentsPollOutcome: Sendable {
    case binaryMissing
    case read(Result<[ClaudeAgentEntry], Error>)

    /// The Claude integration status it reports. It never empties the agents view: only a valid list replaces it.
    public var integrationStatus: IntegrationStatus {
        switch self {
        case .binaryMissing: .notInstalled
        case .read(.success): .ready
        case .read(.failure(let error)): .transientError(ErrorText.short(error))
        }
    }
}
