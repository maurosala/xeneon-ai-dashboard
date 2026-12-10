/// Claude Code hook events the dashboard listens to. Raw values are Claude Code's event names.
public enum ClaudeHookEvent: String, CaseIterable, Sendable {
    case userPromptSubmit = "UserPromptSubmit"
    case stop = "Stop"
    case sessionStart = "SessionStart"
    case sessionEnd = "SessionEnd"
    case preToolUse = "PreToolUse"
    case notification = "Notification"
    case permissionRequest = "PermissionRequest"
    case postToolUse = "PostToolUse"
    case postToolUseFailure = "PostToolUseFailure"
    case stopFailure = "StopFailure"
}

/// How the dashboard subscribes to one event in `settings.json`: the group matcher (nil = none) and whether the
/// handler is async (Claude Code does not wait for it, and it cannot decide or block anything).
public struct ClaudeHookSubscription: Equatable, Sendable {
    public let matcher: String?
    public let isAsync: Bool
}

extension ClaudeHookEvent {
    public var subscription: ClaudeHookSubscription {
        switch self {
        case .userPromptSubmit, .stop, .sessionStart, .sessionEnd:
            return ClaudeHookSubscription(matcher: nil, isAsync: false)
        case .preToolUse, .notification, .permissionRequest, .stopFailure:
            return ClaudeHookSubscription(matcher: nil, isAsync: true)
        case .postToolUse, .postToolUseFailure:
            return ClaudeHookSubscription(matcher: ClaudeHookKeys.requestToolsMatcher, isAsync: true)
        }
    }
}
