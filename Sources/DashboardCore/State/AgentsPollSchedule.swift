import Foundation

/// How often `claude agents` is read: faster while the dashboard window is visible, not at all while the displays
/// sleep (the app reads once on wake).
public enum AgentsPollSchedule {
    public static func interval(visible: Bool, displaysAsleep: Bool) -> TimeInterval? {
        guard !displaysAsleep else { return nil }
        return visible ? AppConstants.agentsPollVisibleInterval : AppConstants.agentsPollHiddenInterval
    }
}
