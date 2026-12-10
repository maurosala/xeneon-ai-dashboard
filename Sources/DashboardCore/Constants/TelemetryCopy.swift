/// Words and separators of the ticker (spec: uppercase, "//"-separated).
public enum TelemetryCopy {
    public static let separator = " // "

    // Provider names as the ticker and the stream rows show them.
    public static let claude = "CLAUDE"
    public static let codex = "CODEX"
    public static let antigravity = "ANTIGRAVITY"

    // Kind words of a ticker item ("14:05 // CLAUDE NEEDS YOU") and the counts of the empty ticker.
    public static let working = "WORKING"
    public static let needsYou = "NEEDS YOU"
    public static let ready = "READY"
    public static let answerReady = "ANSWER READY"
    public static let error = "ERROR"
    public static let idle = "IDLE"
    public static let ended = "ENDED"

    /// Before the time of an event from yesterday: "YESTERDAY 23:40".
    public static let yesterday = "YESTERDAY"

    public static func provider(_ provider: Provider) -> String {
        switch provider {
        case .claude: claude
        case .codex: codex
        case .antigravity: antigravity
        }
    }
}
