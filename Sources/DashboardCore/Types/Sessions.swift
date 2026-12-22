import Foundation

/// Why a session is blocked on the user. "Finished" is not a wait: it is `SessionState.ready`.
public enum WaitReason: String, Codable, Sendable {
    case permission
    case question
    case sandbox
    case dialog
    /// The session proposes a plan (`ExitPlanMode`) and waits for it to be approved (Ruling P4-1).
    case plan
}

extension WaitReason {
    /// The session asks for an authorization (permission, sandbox, plan) rather than for an answer (question, dialog).
    public var isApproval: Bool {
        switch self {
        case .permission, .sandbox, .plan: true
        case .question, .dialog: false
        }
    }
}

public enum SessionState: Equatable, Sendable {
    /// Blocked on the user: a permission, an answer, a sandbox request or a dialog.
    case waiting(WaitReason, since: Date)
    case working(since: Date)
    /// The turn is over and the answer is waiting to be read; not blocked on the user.
    case ready(since: Date)
    case idle(since: Date)
    case failed(since: Date)
    case unknown(since: Date)
}

/// Whether the process behind a session is known to be running.
public enum Liveness: Equatable, Codable, Sendable {
    case processAlive(pid: Int32, startedAt: Date)
    case noProcess(since: Date)
    case unknown
}

/// Whether the data of a session is current or comes from a source that stopped answering.
public enum SessionFreshness: Equatable, Codable, Sendable {
    case fresh
    case stale(lastReceivedAt: Date)
}

public struct SessionEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case promptSubmitted
        case toolStarted(String)
        /// Sign of life during a turn (Codex `token_count`): keeps a working session working, changes nothing else.
        case heartbeat
        case notification(WaitReason)
        case stopped
        /// The user cancelled the turn (Codex `Interrupt`): the session is idle, not ready.
        case interrupted
        /// The turn ended on an error (Antigravity `Stop` with `terminationReason: ERROR`): the session failed.
        case failed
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
    /// The tool an event names when its kind does not carry one (Codex's `request_permissions` wait): it becomes the
    /// session's last action, so the detail shows the tool the session waits on (M2). `nil` for every other event.
    public let action: String?

    public init(
        provider: Provider, sessionId: String, project: String, timestamp: Date, kind: Kind, isFromSubagent: Bool = false,
        action: String? = nil
    ) {
        self.provider = provider
        self.sessionId = sessionId
        self.project = project
        self.timestamp = timestamp
        self.kind = kind
        self.isFromSubagent = isFromSubagent
        self.action = action
    }
}

extension SessionEvent {
    /// The `SessionSnapshot.ID` of the session the event belongs to.
    var sessionKey: SessionSnapshot.ID { "\(provider.rawValue):\(sessionId)" }

    /// A Claude session's own turn ended (`Stop`, `StopFailure`), so its usage now counts in the Anthropic limits.
    var endsAClaudeTurn: Bool {
        guard provider == .claude, !isFromSubagent else { return false }
        switch kind {
        case .stopped, .failed: return true
        default: return false
        }
    }
}

/// A tool named by an event, and when (`ClaudePermissionPairing`). Codable: it is part of the saved session state.
struct ToolMark: Equatable, Codable, Sendable {
    let name: String
    let at: Date
}

/// When the hooks last heard of each session, and when the ended ones ended (`SessionStateMachine.activity`), keyed
/// by `SessionSnapshot.ID`. `ClaudeSessionMerger` uses it to tell whether the hooks know more than a stale
/// `claude agents` view.
struct HookActivity: Equatable, Sendable {
    var lastEventAt: [SessionSnapshot.ID: Date] = [:]
    /// Tombstones of ended sessions, kept `AppConstants.recentSessionWindow`; a later event of the session clears it.
    var endedAt: [SessionSnapshot.ID: Date] = [:]
}

/// Codable (synthesized) so the engine can save the `claude agents` view (`ClaudeAgentsRecord`).
public struct SessionSnapshot: Equatable, Identifiable, Codable, Sendable {
    public let provider: Provider
    public let sessionId: String
    // Settable inside Core only: the `claude agents` reconciler and merger derive snapshots from others.
    public internal(set) var project: String
    public internal(set) var state: SessionState
    public internal(set) var lastAction: String?
    public internal(set) var liveness: Liveness
    public internal(set) var freshness: SessionFreshness
    public internal(set) var name: String?
    public internal(set) var cwd: String?
    /// True when the session was first seen already waiting: how long it waited is unknown.
    public internal(set) var waitObservedOnly: Bool
    public internal(set) var pid: Int32?
    /// A Bash tool command of the session still runs in the background (`claude agents` sessions only); nil when not,
    /// and in views saved before this existed.
    public internal(set) var runsBackgroundCommand: Bool?
    /// Start of a ready/failed state that expired to idle without new activity.
    public internal(set) var expiredResultSince: Date? = nil

    public var id: String { "\(provider.rawValue):\(sessionId)" }

    public init(
        provider: Provider, sessionId: String, project: String, state: SessionState, lastAction: String?,
        liveness: Liveness = .unknown, freshness: SessionFreshness = .fresh, name: String? = nil,
        cwd: String? = nil, waitObservedOnly: Bool = false, pid: Int32? = nil, runsBackgroundCommand: Bool? = nil
    ) {
        self.provider = provider
        self.sessionId = sessionId
        self.project = project
        self.state = state
        self.lastAction = lastAction
        self.liveness = liveness
        self.freshness = freshness
        self.name = name
        self.cwd = cwd
        self.waitObservedOnly = waitObservedOnly
        self.pid = pid
        self.runsBackgroundCommand = runsBackgroundCommand
    }
}

extension SessionState {
    /// When the session entered its current state.
    public var since: Date {
        switch self {
        case .waiting(_, let since), .working(let since), .ready(let since),
             .idle(let since), .failed(let since), .unknown(let since): since
        }
    }

    /// Blocked on the user (a permission, an answer, a sandbox request or a dialog); a ready answer is not a wait.
    public var isWaiting: Bool {
        if case .waiting = self { true } else { false }
    }

    public var isWorking: Bool {
        if case .working = self { true } else { false }
    }

    public var isIdle: Bool {
        if case .idle = self { true } else { false }
    }

    public var isReady: Bool {
        if case .ready = self { true } else { false }
    }
}

/// One count in a session header: the zone header (requests, ready answers, working) or the inactive group's header
/// (errors, unknown states); see `SessionGroups`.
public struct SessionCount: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case waiting
        case idle
        case ready
        case working
        case failed
        case unknown
    }

    public let kind: Kind
    public let value: Int

    public init(_ kind: Kind, _ value: Int) {
        self.kind = kind
        self.value = value
    }
}

/// Same wire shape as the compiler-synthesized coding of the first model (`{"waiting":{"_0":"permission","since":1}}`),
/// so saved files keep loading. A stored `waiting(finished)` (the old "finished" wait) decodes as `ready`.
extension SessionState: Codable {
    private enum CodingKeys: String, CodingKey {
        case waiting, working, ready, idle, failed, unknown
    }

    private enum WaitingKeys: String, CodingKey {
        case reason = "_0"
        case since
    }

    private enum SinceKeys: String, CodingKey {
        case since
    }

    private static let legacyFinishedReason = "finished"

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.waiting) {
            let nested = try container.nestedContainer(keyedBy: WaitingKeys.self, forKey: .waiting)
            let since = try nested.decode(Date.self, forKey: .since)
            let raw = try nested.decode(String.self, forKey: .reason)
            if raw == Self.legacyFinishedReason {
                self = .ready(since: since)
            } else if let reason = WaitReason(rawValue: raw) {
                self = .waiting(reason, since: since)
            } else {
                throw DecodingError.dataCorruptedError(
                    forKey: .reason, in: nested, debugDescription: "Unknown wait reason \(raw)"
                )
            }
            return
        }
        let builders: [(CodingKeys, (Date) -> SessionState)] = [
            (.working, { .working(since: $0) }), (.ready, { .ready(since: $0) }), (.idle, { .idle(since: $0) }),
            (.failed, { .failed(since: $0) }), (.unknown, { .unknown(since: $0) }),
        ]
        for (key, build) in builders where container.contains(key) {
            let nested = try container.nestedContainer(keyedBy: SinceKeys.self, forKey: key)
            self = build(try nested.decode(Date.self, forKey: .since))
            return
        }
        throw DecodingError.dataCorrupted(
            .init(codingPath: decoder.codingPath, debugDescription: "Unknown session state")
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .waiting(let reason, let since):
            var nested = container.nestedContainer(keyedBy: WaitingKeys.self, forKey: .waiting)
            try nested.encode(reason, forKey: .reason)
            try nested.encode(since, forKey: .since)
        case .working(let since): try encodeSince(since, key: .working, in: &container)
        case .ready(let since): try encodeSince(since, key: .ready, in: &container)
        case .idle(let since): try encodeSince(since, key: .idle, in: &container)
        case .failed(let since): try encodeSince(since, key: .failed, in: &container)
        case .unknown(let since): try encodeSince(since, key: .unknown, in: &container)
        }
    }

    private func encodeSince(
        _ since: Date, key: CodingKeys, in container: inout KeyedEncodingContainer<CodingKeys>
    ) throws {
        var nested = container.nestedContainer(keyedBy: SinceKeys.self, forKey: key)
        try nested.encode(since, forKey: .since)
    }
}

extension SessionSnapshot {
    /// Display order: waiting (oldest first), ready, working, then idle/failed/unknown (most recent first).
    public static func isOrderedBefore(_ lhs: SessionSnapshot, _ rhs: SessionSnapshot) -> Bool {
        let lRank = lhs.state.sortRank
        let rRank = rhs.state.sortRank
        if lRank != rRank { return lRank < rRank }
        let lDate = lhs.state.since
        let rDate = rhs.state.since
        if lDate != rDate { return lRank == SessionState.waitingRank ? lDate < rDate : lDate > rDate }
        return lhs.id < rhs.id
    }
}

extension SessionState {
    static let waitingRank = 0

    var sortRank: Int {
        switch self {
        case .waiting: Self.waitingRank
        case .ready: 1
        case .working: 2
        case .idle, .failed, .unknown: 3
        }
    }
}
