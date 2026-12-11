import Foundation

/// Folds one `claude agents --json --all` output into the previous view (pure). The view is keyed by identity:
/// `sessionId`, else the background `id`, else "pid@startedAt" (so a reused pid with another start is a new process).
///
/// - Mapping: `state` (background) wins over `status` (interactive); see `ClaudeAgentsMapping`.
/// - `since` is kept while the mapped state keeps the same kind; a session first seen already waiting is
///   `waitObservedOnly` until its state changes.
/// - A session of the previous view missing from a valid output becomes `noProcess(since: now)` (and idle unless
///   idle or failed already); it drops out `AppConstants.deadSessionRetention` later.
/// - `markStale` keeps the view as it is after a failed read, flagged stale. A stale snapshot drops out
///   `deadSessionRetention` after the last valid read, so a source that stopped answering cannot freeze it forever.
/// - An expired snapshot of the previous view counts as never seen.
public enum ClaudeAgentsReconciler {
    public static func reconcile(
        previous: [String: SessionSnapshot], entries: [ClaudeAgentEntry], now: Date
    ) -> [String: SessionSnapshot] {
        let current = previous.filter { !isExpired($0.value, at: now) }
        var view: [String: SessionSnapshot] = [:]
        for entry in entries {
            guard let key = identity(of: entry), view[key] == nil else { continue }
            view[key] = snapshot(of: entry, key: key, previous: current[key], now: now)
        }
        for (key, old) in current where view[key] == nil {
            let gone = departed(old, at: now)
            if !isExpired(gone, at: now) { view[key] = gone }
        }
        return view
    }

    /// The same view after a failed read: fresh snapshots become stale as of `lastReceivedAt` (the last valid read),
    /// snapshots already stale keep their date; only those expired at `now` are removed.
    public static func markStale(
        previous: [String: SessionSnapshot], lastReceivedAt: Date, now: Date
    ) -> [String: SessionSnapshot] {
        previous
            .mapValues { snapshot in
                guard snapshot.freshness == .fresh else { return snapshot }
                var stale = snapshot
                stale.freshness = .stale(lastReceivedAt: lastReceivedAt)
                return stale
            }
            .filter { !isExpired($0.value, at: now) }
    }

    /// A session whose process is gone, or whose data stopped being updated, `deadSessionRetention` ago.
    public static func isExpired(_ snapshot: SessionSnapshot, at now: Date) -> Bool {
        if case .stale(let lastReceivedAt) = snapshot.freshness,
           now.timeIntervalSince(lastReceivedAt) >= AppConstants.deadSessionRetention {
            return true
        }
        guard case .noProcess(let since) = snapshot.liveness else { return false }
        return now.timeIntervalSince(since) >= AppConstants.deadSessionRetention
    }

    static func identity(of entry: ClaudeAgentEntry) -> String? {
        if let sessionId = entry.sessionId, !sessionId.isEmpty { return sessionId }
        if let id = entry.id, !id.isEmpty { return id }
        guard let pid = entry.pid, let startedAt = entry.startedAt else { return nil }
        let milliseconds = Int64(startedAt.timeIntervalSince1970 * AppConstants.millisecondsPerSecond)
        return "\(pid)\(ClaudeAgentsKeys.processIdentitySeparator)\(milliseconds)"
    }

    private static func snapshot(of entry: ClaudeAgentEntry, key: String, previous: SessionSnapshot?, now: Date) -> SessionSnapshot {
        let mapped = ClaudeAgentsMapping.state(of: entry, at: now)
        let unchanged = previous.flatMap { $0.state.hasSameKind(as: mapped) ? $0 : nil }
        return SessionSnapshot(
            provider: .claude, sessionId: key,
            project: entry.cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "",
            state: unchanged?.state ?? mapped, lastAction: nil,
            liveness: liveness(of: entry, previous: previous?.liveness, now: now),
            freshness: .fresh, name: entry.name, cwd: entry.cwd,
            waitObservedOnly: unchanged?.waitObservedOnly ?? (previous == nil && mapped.isWaiting),
            pid: entry.pid, runsBackgroundCommand: entry.hasBackgroundCommand ? true : nil
        )
    }

    /// A pid without `startedAt` keeps the start already known for that pid (else `now`), so the view stays stable.
    private static func liveness(of entry: ClaudeAgentEntry, previous: Liveness?, now: Date) -> Liveness {
        guard let pid = entry.pid else { return .unknown }
        if let startedAt = entry.startedAt { return .processAlive(pid: pid, startedAt: startedAt) }
        if case .processAlive(pid, let knownStart)? = previous { return .processAlive(pid: pid, startedAt: knownStart) }
        return .processAlive(pid: pid, startedAt: now)
    }

    /// The snapshot of a session whose process is gone since `now` (and idle unless idle or failed already); one
    /// already gone keeps its date. Fresh: the departure is known, not assumed.
    static func departed(_ snapshot: SessionSnapshot, at now: Date) -> SessionSnapshot {
        if case .noProcess = snapshot.liveness { return refreshed(snapshot) }
        var gone = refreshed(snapshot)
        gone.liveness = .noProcess(since: now)
        gone.waitObservedOnly = false
        gone.runsBackgroundCommand = nil
        switch snapshot.state {
        case .idle, .failed: break
        default: gone.state = .idle(since: now)
        }
        return gone
    }

    private static func refreshed(_ snapshot: SessionSnapshot) -> SessionSnapshot {
        var fresh = snapshot
        fresh.freshness = .fresh
        return fresh
    }
}

extension SessionState {
    /// Same case (and same wait reason), whatever `since`.
    func hasSameKind(as other: SessionState) -> Bool {
        switch (self, other) {
        case (.waiting(let lhs, _), .waiting(let rhs, _)): lhs == rhs
        case (.working, .working), (.ready, .ready), (.idle, .idle), (.failed, .failed), (.unknown, .unknown): true
        default: false
        }
    }
}
