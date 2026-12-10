/// Bounds of the request text the relay extracts from a hook call (Global Constraints, "Text bounds"). A longer text
/// is cut and `ellipsis` is appended.
public enum RequestTextLimits {
    public static let maxQuestions = 4
    public static let maxOptions = 6

    public static let header = 60
    public static let question = 400
    public static let optionLabel = 120
    public static let plan = 4_000
    public static let toolInputSummary = 600
    public static let notificationMessage = 300
    public static let failureDetails = 200

    public static let ellipsis = "…"

    /// `tool_input` keys tried in this order for the summary of a permission request; the first non-empty string wins.
    public static let toolInputSummaryKeys = ["command", "file_path", "notebook_path", "path", "url", "pattern", "query"]
}
