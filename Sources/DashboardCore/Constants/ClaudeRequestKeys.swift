/// Field names of the Claude hook stdin that carry request text (`ClaudeRequestExtractor`).
enum ClaudeRequestKeys {
    static let sessionId = "session_id"
    /// Present, and non-empty, in the stdin of a subagent's hook call.
    static let agentId = "agent_id"
    static let toolName = "tool_name"
    static let toolInput = "tool_input"
    static let notificationType = "notification_type"
    static let message = "message"
    static let error = "error"
    static let errorDetails = "error_details"

    // AskUserQuestion and ExitPlanMode tool_input
    static let questions = "questions"
    static let question = "question"
    static let header = "header"
    static let options = "options"
    static let optionLabel = "label"
    static let multiSelect = "multiSelect"
    static let plan = "plan"
}
