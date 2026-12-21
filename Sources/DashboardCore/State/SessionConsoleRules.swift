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
    /// The process behind the session is gone: the row goes to the inactive group with "process ended".
    public var hasEndedProcess: Bool {
        if case .noProcess = liveness { true } else { false }
    }

    /// "background task": a Bash tool command still runs while the session does not work (it waits or has its answer
    /// ready), its process alive. The state stays what it is: Claude can be answered.
    public var showsBackgroundCommand: Bool {
        runsBackgroundCommand == true && !state.isWorking && !hasEndedProcess
    }

    /// The source stopped answering (`claude agents` reads failing): the row shows its last known state, flagged.
    public var isStale: Bool {
        if case .stale = freshness { true } else { false }
    }

    /// Row and detail title: the session name (`claude agents`, the Codex thread name, the Antigravity conversation
    /// title), else the project folder, else "Conversation" and the id's last six hex digits, dashes removed (M4: UUIDs
    /// of one provider often share their first digits; an id without any hex digit is shown as it is).
    public var title: String {
        [name ?? "", project].first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? fallbackTitle
    }

    private var fallbackTitle: String { Self.fallbackTitle(sessionId: sessionId) }

    /// "Conversation" and the id's last six hex digits, or the id as it is without any: the title of a session with
    /// neither name nor project, also for an Activity Stream row whose session is gone.
    static func fallbackTitle(sessionId: String) -> String {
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

    /// The process pid TECHNICAL shows; none once the process ended.
    public var livePID: Int32? {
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

    /// "6m" in the state, or "at least 6m" for a wait first seen already under way.
    public func timeInState(now: Date) -> TimeInState {
        let elapsed = DurationFormatter.short(now.timeIntervalSince(state.since))
        return state.isWaiting && waitObservedOnly ? .observedWaiting(elapsed) : .inState(elapsed)
    }
}

extension SessionGroups {
    /// Display only. AUTO keeps its separate supervision priority window.
    public static func showsError(_ session: SessionSnapshot, now: Date, window: TimeInterval) -> Bool {
        guard !session.hasEndedProcess, case .failed(let since) = session.state else { return false }
        return session.runsBackgroundCommand == true || now.timeIntervalSince(since) < window
    }

    public static func make(_ sessions: [SessionSnapshot], now: Date,
                            errorWindow: TimeInterval = AppConstants.readyPriorityWindow) -> SessionGroups {
        let ordered = sessions.sorted(by: SessionSnapshot.isOrderedBefore)
        let live = ordered.filter { !$0.hasEndedProcess }
        let errors = live.filter { showsError($0, now: now, window: errorWindow) }.sorted {
            SupervisionPriority.isPreferred($0, over: $1, level: .error)
        }
        let errorIDs = Set(errors.map(\.id))
        return SessionGroups(
            requests: live.filter(isRequest),
            errors: errors,
            ready: live.filter(isReady),
            working: live.filter(isWorking),
            inactive: ordered.filter { isInactive($0) && !errorIDs.contains($0.id) }
        )
    }

    /// How many live sessions are requests, working and ready. None depends on the clock (only the errors group does),
    /// so state builders use this instead of `make`.
    public static func liveCounts(of sessions: [SessionSnapshot]) -> (requests: Int, working: Int, ready: Int) {
        let live = sessions.filter { !$0.hasEndedProcess }
        return (live.filter(isRequest).count, live.filter(isWorking).count, live.filter(isReady).count)
    }

    private static func isRequest(_ session: SessionSnapshot) -> Bool { session.state.statusKind.isRequest }
    private static func isReady(_ session: SessionSnapshot) -> Bool { session.state.statusKind == .ready }
    private static func isWorking(_ session: SessionSnapshot) -> Bool { session.state.statusKind == .working }

    /// Requests, recent errors, ready answers and working sessions: the rows always shown.
    public var active: [SessionSnapshot] { requests + errors + ready + working }

    public var isEmpty: Bool { active.isEmpty && inactive.isEmpty }

    /// Zone header (Ruling R3): requests and working always (the request count turns amber only above 0), ready
    /// answers when there are some.
    public var headerCounts: [SessionCount] {
        [SessionCount(.waiting, requests.count)]
            + (errors.isEmpty ? [] : [SessionCount(.failed, errors.count)])
            + (ready.isEmpty ? [] : [SessionCount(.ready, ready.count)])
            + [SessionCount(.working, working.count)]
    }

    /// Beside "Inactive and ended (N)": errors and unknown states in the group, when there are some, so a collapsed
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
    public static func make(mode: DetailMode, hasProviders: Bool, isAlerting: Bool) -> DetailHeader {
        guard hasProviders else { return .hidden }
        return switch mode {
        case .follow: .auto
        case .pinned, .overview: .manual(isAlerting: isAlerting)
        case .statistics: .hidden
        }
    }
}
