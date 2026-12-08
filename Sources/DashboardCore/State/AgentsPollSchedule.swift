import Foundation

/// How often `claude agents` is read: faster while the dashboard window is visible, not at all while the displays
/// sleep (the app reads once on wake).
public enum AgentsPollSchedule {
    public static func interval(visible: Bool, displaysAsleep: Bool) -> TimeInterval? {
        guard !displaysAsleep else { return nil }
        return visible ? AppConstants.agentsPollVisibleInterval : AppConstants.agentsPollHiddenInterval
    }

    /// How long to wait before the next read: what is left of the current interval since `lastReadAt`, clamped to
    /// `0...interval` (a clock set back never postpones a read beyond one interval), at once when nothing was read
    /// yet, `nil` while the displays sleep. Recomputed on every visibility change, so a window that becomes visible
    /// after a long hidden wait reads at once.
    public static func delay(lastReadAt: Date?, now: Date, visible: Bool, displaysAsleep: Bool) -> TimeInterval? {
        guard let interval = interval(visible: visible, displaysAsleep: displaysAsleep) else { return nil }
        guard let lastReadAt else { return 0 }
        return min(max(interval - now.timeIntervalSince(lastReadAt), 0), interval)
    }
}
