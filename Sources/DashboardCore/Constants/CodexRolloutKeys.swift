/// Fixed values found in Codex rollout lines.
enum CodexRolloutKeys {
    static let sessionMetaType = "session_meta"
    static let eventMessageType = "event_msg"
    static let responseItemType = "response_item"
    /// `response_item` payload types that are a tool call made during a turn.
    static let toolCallTypes: Set<String> = ["function_call", "custom_tool_call", "local_shell_call"]
    static let tokenCountType = "token_count"
    static let taskStartedType = "task_started"
    static let taskCompleteType = "task_complete"
    static let idPrefix = "codex:"
    static let idSeparator = ":"
    static let fiveHourWindowMinutes = 300
    static let weeklyWindowMinutes = 10_080
}
