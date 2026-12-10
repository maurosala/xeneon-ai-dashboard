/// Fixed values of the extra Claude Code hooks (phase 4): tools whose requests the dashboard reads, the matcher
/// that subscribes to them, and the two handler keys a subscription adds to `settings.json`.
public enum ClaudeHookKeys {
    // Tool names
    public static let askUserQuestion = "AskUserQuestion"
    public static let exitPlanMode = "ExitPlanMode"
    public static let requestTools: Set<String> = [askUserQuestion, exitPlanMode]
    /// A permission for this tool asks to run a shell command: the Detail calls its summary "Command".
    public static let bashTool = "Bash"

    /// An exact list: Claude Code reads a matcher made only of letters, digits, `_` and `|` as tool names.
    public static let requestToolsMatcher = "\(askUserQuestion)|\(exitPlanMode)"

    // Notification types (`notification_type`) that change a session; every other type is ignored
    public static let permissionPromptNotification = "permission_prompt"
    /// The `permission_prompt` message of a plan approval: it names no tool, so the text decides (Claude Code 2.1.339).
    public static let planApprovalMessage = "approval for the plan"
    public static let agentNeedsInputNotification = "agent_needs_input"
    public static let questionNotifications: Set<String> = ["idle_prompt", agentNeedsInputNotification]
    public static let dialogNotifications: Set<String> = ["elicitation_dialog", "elicitation_url_dialog"]
    /// Notification types whose message is kept as request text (a notification with no type is kept too).
    public static let requestNotifications: Set<String> =
        dialogNotifications.union([permissionPromptNotification, agentNeedsInputNotification])

    // settings.json: group and handler keys
    public static let matcher = "matcher"
    public static let async = "async"
}
