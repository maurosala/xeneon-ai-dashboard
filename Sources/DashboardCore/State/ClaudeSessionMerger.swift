import Foundation

/// Merges the `claude agents` view with the hook-derived sessions (pure), for the same Claude `sessionId`:
/// - agents win on liveness, name, pid and cwd, always;
/// - agents win on state, except (Ruling R5) when agents say `.unknown` (the hook state stands), `.idle` while the
///   hooks say `.ready` or `.failed` while the process lives (the hook state stands: agents report a finished or
///   failed turn as idle; once the process is gone the session stays idle), or `permission prompt` while the hooks
///   say question or plan (the hook state and its `since` stand);
/// - hooks lend `lastAction`, and `project` when they have one (else the agents cwd's last component stays);
/// - when both see the same kind of state, the earlier `since` (the hooks saw it start) wins and the wait is no
///   longer "observed only".
///
/// A stale agents snapshot (the reads are failing) yields to the hooks when they heard of the session after the last
/// valid read (`HookActivity`): a session the hooks saw end shows as ended ("process ended", idle), one with a
/// later hook event shows the hook state. The row then shows what the hooks know, so it is no longer flagged stale.
/// An ended one drops out no later than the stale snapshot would have (it ended after the last valid read).
///
/// Hook sessions the agents never listed stay as they are (liveness `.unknown`); Codex sessions are untouched.
/// At read time, a ready agents session becomes idle after `finishedWaitExpiry`, and dead ones past their retention
/// are dropped.
enum ClaudeSessionMerger {
    static func merge(
        hook: [SessionSnapshot], activity: HookActivity = HookActivity(), agents: [SessionSnapshot], now: Date
    ) -> [SessionSnapshot] {
        let hookClaude = Dictionary(
            hook.filter { $0.provider == .claude }.map { ($0.sessionId, $0) }, uniquingKeysWith: { first, _ in first }
        )
        let listed = agents
            .filter { !ClaudeAgentsReconciler.isExpired($0, at: now) }
            .map { merged($0, hook: hookClaude[$0.sessionId], activity: activity, now: now) }
        let listedIds = Set(listed.map(\.sessionId))
        return listed + hook.filter { $0.provider != .claude || !listedIds.contains($0.sessionId) }
    }

    private static func merged(
        _ agents: SessionSnapshot, hook: SessionSnapshot?, activity: HookActivity, now: Date
    ) -> SessionSnapshot {
        if let endedAt = endedAfterLastRead(agents, activity: activity) {
            return ClaudeAgentsReconciler.departed(agents, at: endedAt)
        }
        var session = agents
        if let hook {
            session.lastAction = session.lastAction ?? hook.lastAction
            if !hook.project.isEmpty { session.project = hook.project }
            if heardAfterLastRead(agents, activity: activity) {
                session.state = hook.state
                session.waitObservedOnly = false
                session.freshness = .fresh
            } else if hookStateWins(hook.state, over: session) {
                session.state = hook.state
                session.waitObservedOnly = false
            }
        }
        if session.state.isIdle, let hook, hook.state.isIdle, session.state == hook.state {
            session.expiredResultSince = hook.expiredResultSince
        }
        if case .ready(let since) = session.state, now.timeIntervalSince(since) >= AppConstants.finishedWaitExpiry {
            session.expiredResultSince = since
            session.state = .idle(since: since.addingTimeInterval(AppConstants.finishedWaitExpiry))
        }
        return session
    }

    /// When the hooks saw a stale session end after the last valid read.
    private static func endedAfterLastRead(_ agents: SessionSnapshot, activity: HookActivity) -> Date? {
        guard case .stale(let lastReceivedAt) = agents.freshness,
              let endedAt = activity.endedAt[agents.id], endedAt > lastReceivedAt else { return nil }
        return endedAt
    }

    /// The hooks had an event of a stale session after the last valid read.
    private static func heardAfterLastRead(_ agents: SessionSnapshot, activity: HookActivity) -> Bool {
        guard case .stale(let lastReceivedAt) = agents.freshness,
              let lastEventAt = activity.lastEventAt[agents.id] else { return false }
        return lastEventAt > lastReceivedAt
    }

    private static func hookStateWins(_ hook: SessionState, over agents: SessionSnapshot) -> Bool {
        switch (hook, agents.state) {
        case (_, .unknown): return true
        // `claude agents` reports a finished or failed turn as idle: while the process lives the hook state stands.
        case (.ready, .idle), (.failed, .idle): return !agents.hasEndedProcess
        // `claude agents` reports a question or a plan as a permission prompt (it is one for Claude): the hooks know which.
        case (.waiting(.question, _), .waiting(.permission, _)), (.waiting(.plan, _), .waiting(.permission, _)): return true
        default: return hook.hasSameKind(as: agents.state) && hook.since < agents.state.since
        }
    }
}
