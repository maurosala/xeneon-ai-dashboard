/// Claude Code hook events the dashboard listens to. Raw values are Claude Code's event names.
public enum ClaudeHookEvent: String, CaseIterable, Sendable {
    case userPromptSubmit = "UserPromptSubmit"
    case preToolUse = "PreToolUse"
    case notification = "Notification"
    case stop = "Stop"
    case sessionStart = "SessionStart"
    case sessionEnd = "SessionEnd"
}
