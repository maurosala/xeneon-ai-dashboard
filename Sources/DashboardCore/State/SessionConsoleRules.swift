import Foundation

extension SessionStatusKind {
    /// "Aspetta te": the only rows that pulse amber.
    public var isRequest: Bool {
        switch self {
        case .awaitingAnswer, .awaitingApproval: true
        case .working, .ready, .idle, .failed, .unknown: false
        }
    }
}

extension SessionState {
    /// Ruling R4: failed and unknown keep their own state, never shown as idle.
    public var statusKind: SessionStatusKind {
        switch self {
        case .waiting(let reason, _): reason.isApproval ? .awaitingApproval : .awaitingAnswer
        case .working: .working
        case .ready: .ready
        case .idle: .idle
        case .failed: .failed
        case .unknown: .unknown
        }
    }
}

extension SessionSnapshot {
    /// The process behind the session is gone: the row goes to the inactive group with "processo terminato".
    public var hasEndedProcess: Bool {
        if case .noProcess = liveness { true } else { false }
    }

    /// The source stopped answering (`claude agents` reads failing): the row shows its last known state, flagged.
    public var isStale: Bool {
        if case .stale = freshness { true } else { false }
    }

    /// Row and detail title: the session name (`claude agents`, the Codex thread name, the Antigravity conversation
    /// title), else the project folder, else "Conversazione" and the id's last six hex digits, dashes removed (M4: UUIDs
    /// of one provider often share their first digits; an id without any hex digit is shown as it is).
    public var title: String {
        [name ?? "", project].first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? fallbackTitle
    }

    private var fallbackTitle: String {
        let digits = String(sessionId.filter(\.isHexDigit).suffix(SessionTitleCopy.fallbackIdDigits))
        return digits.isEmpty ? sessionId : "\(SessionTitleCopy.fallbackPrefix) \(digits)"
    }

    /// The tool a permission request is about, when the hook gave one (the last tool started: a tool name such as
    /// "Bash", never the command itself). Other waits have no text of their own here: a question's last action is the
    /// tool before it, so the detail points to the app.
    public var requestTool: String? {
        guard case .waiting(.permission, _) = state, let lastAction,
              !lastAction.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return lastAction
    }

    /// The pid to look up the host app from ("Apri nell'app"); none once the process ended.
    public var openablePID: Int32? {
        switch liveness {
        case .noProcess: nil
        case .processAlive(let alivePID, _): pid ?? alivePID
        case .unknown: pid
        }
    }

    /// When the running process started, when known.
    public var processStartedAt: Date? {
        if case .processAlive(_, let startedAt) = liveness { startedAt } else { nil }
    }

    /// "6m" in the state, or "rilevata in attesa da 6m" for a wait first seen already under way.
    public func timeInState(now: Date) -> TimeInState {
        let elapsed = DurationFormatter.short(now.timeIntervalSince(state.since))
        return state.isWaiting && waitObservedOnly ? .observedWaiting(elapsed) : .inState(elapsed)
    }
}

extension SessionGroups {
    public static func make(_ sessions: [SessionSnapshot]) -> SessionGroups {
        let ordered = sessions.sorted(by: SessionSnapshot.isOrderedBefore)
        let live = ordered.filter { !$0.hasEndedProcess }
        return SessionGroups(
            requests: live.filter { $0.state.statusKind.isRequest },
            ready: live.filter { $0.state.statusKind == .ready },
            working: live.filter { $0.state.statusKind == .working },
            inactive: ordered.filter(isInactive)
        )
    }

    /// Requests, ready answers and working sessions: the rows always shown.
    public var active: [SessionSnapshot] { requests + ready + working }

    public var isEmpty: Bool { active.isEmpty && inactive.isEmpty }

    /// Zone header (Ruling R3): requests and working always (the request count turns amber only above 0), ready
    /// answers when there are some.
    public var headerCounts: [SessionCount] {
        [SessionCount(.waiting, requests.count)]
            + (ready.isEmpty ? [] : [SessionCount(.ready, ready.count)])
            + [SessionCount(.working, working.count)]
    }

    /// Beside "Inattive e concluse (N)": errors and unknown states in the group, when there are some, so a collapsed
    /// group never hides them.
    public var inactiveCounts: [SessionCount] {
        let failed = inactive.filter { $0.state.statusKind == .failed }.count
        let unknown = inactive.filter { $0.state.statusKind == .unknown }.count
        return (failed > 0 ? [SessionCount(.failed, failed)] : []) + (unknown > 0 ? [SessionCount(.unknown, unknown)] : [])
    }

    private static func isInactive(_ session: SessionSnapshot) -> Bool {
        if session.hasEndedProcess { return true }
        switch session.state.statusKind {
        case .idle, .failed, .unknown: return true
        case .working, .awaitingAnswer, .awaitingApproval, .ready: return false
        }
    }
}

extension DetailHeader {
    public static func make(mode: DetailMode, content: DetailContent) -> DetailHeader {
        if content == .noProviders { return .hidden }
        if case .follow = mode { return .following }
        return .pinned
    }
}
