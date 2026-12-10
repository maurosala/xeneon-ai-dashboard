import Foundation

/// Claude's `PreToolUse` and `PermissionRequest` hooks are both async, so each relay stamps its own time after its
/// own start: the two lines of one tool call can be stamped, and arrive, in either order. For Claude's main session,
/// a tool start and a permission request naming the same tool within `AppConstants.claudePermissionPairTolerance`
/// are one pair, and the permission wait wins whatever order they arrive in. The tool's real start after approval
/// comes later than that (a person answers), so it still ends the wait. Codex hooks are not async: unchanged.
enum ClaudePermissionPairing {
    /// The tool a Claude main-session permission request names, if this event is one.
    static func permission(_ event: SessionEvent) -> ToolMark? {
        guard isPairable(event), event.kind == .notification(.permission),
              let tool = event.action, !tool.isEmpty else { return nil }
        return ToolMark(name: tool, at: event.timestamp)
    }

    /// The tool a Claude main-session tool start names, if this event is one.
    static func start(_ event: SessionEvent) -> ToolMark? {
        guard isPairable(event), case .toolStarted(let tool) = event.kind, !tool.isEmpty else { return nil }
        return ToolMark(name: tool, at: event.timestamp)
    }

    /// Whether a permission request and a tool start are the two lines of one tool call.
    static func pairs(permission: ToolMark, start: ToolMark) -> Bool {
        let gap = start.at.timeIntervalSince(permission.at)
        return permission.name == start.name && gap.magnitude <= AppConstants.claudePermissionPairTolerance
    }

    /// Whether a tool start event is the other line of the permission text shown for its session.
    static func pairs(_ request: RequestText, start event: SessionEvent) -> Bool {
        guard let start = start(event), request.provider == .claude, request.kind == .permission,
              let tool = request.toolName else { return false }
        return pairs(permission: ToolMark(name: tool, at: request.observedAt), start: start)
    }

    private static func isPairable(_ event: SessionEvent) -> Bool {
        event.provider == .claude && !event.isFromSubagent
    }
}
