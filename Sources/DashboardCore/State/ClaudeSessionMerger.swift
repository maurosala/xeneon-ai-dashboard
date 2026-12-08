import Foundation

/// Merges the `claude agents` view with the hook-derived sessions (pure), for the same Claude `sessionId`:
/// - agents win on liveness, name, pid and cwd, always;
/// - agents win on state, except (Ruling R5) when agents say `.unknown` (the hook state stands) or `.idle` while the
///   hooks say `.ready` while the process lives (the ready answer stands: agents report a finished turn as idle; once
///   the process is gone the session stays idle);
/// - a stale agents snapshot (the last read failed) no longer overrides a hook state that changed after the last valid
///   read: the hooks kept working and know better;
/// - hooks lend `lastAction`, and `project` when they have one (else the agents cwd's last component stays);
/// - when both see the same kind of state, the earlier `since` (the hooks saw it start) wins and the wait is no
///   longer "observed only".
/// Hook sessions the agents never listed stay as they are (liveness `.unknown`); Codex sessions are untouched.
/// At read time, a ready agents session becomes idle after `finishedWaitExpiry`, and dead ones past their retention
/// are dropped.
enum ClaudeSessionMerger {
    static func merge(hook: [SessionSnapshot], agents: [SessionSnapshot], now: Date) -> [SessionSnapshot] {
        let hookClaude = Dictionary(
            hook.filter { $0.provider == .claude }.map { ($0.sessionId, $0) }, uniquingKeysWith: { first, _ in first }
        )
        let listed = agents
            .filter { !ClaudeAgentsReconciler.isExpired($0, at: now) }
            .map { merged($0, hook: hookClaude[$0.sessionId], now: now) }
        let listedIds = Set(listed.map(\.sessionId))
        return listed + hook.filter { $0.provider != .claude || !listedIds.contains($0.sessionId) }
    }

    private static func merged(_ agents: SessionSnapshot, hook: SessionSnapshot?, now: Date) -> SessionSnapshot {
        var session = agents
        if let hook {
            session.lastAction = session.lastAction ?? hook.lastAction
            if !hook.project.isEmpty { session.project = hook.project }
            if hookStateWins(hook.state, over: session) {
                session.state = hook.state
                session.waitObservedOnly = false
            }
        }
        if case .ready(let since) = session.state, now.timeIntervalSince(since) >= AppConstants.finishedWaitExpiry {
            session.state = .idle(since: since.addingTimeInterval(AppConstants.finishedWaitExpiry))
        }
        return session
    }

    private static func hookStateWins(_ hook: SessionState, over agents: SessionSnapshot) -> Bool {
        if case .stale(let lastReceivedAt) = agents.freshness, hook.since > lastReceivedAt { return true }
        switch (hook, agents.state) {
        case (_, .unknown): return true
        case (.ready, .idle): return !agents.hasEndedProcess
        default: return hook.hasSameKind(as: agents.state) && hook.since < agents.state.since
        }
    }
}
