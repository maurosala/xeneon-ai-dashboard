/// Words and separators of the telemetry line (spec: uppercase, "//"-separated).
public enum TelemetryCopy {
    public static let separator = " // "
    public static let claude = "CLAUDE"
    public static let codex = "CODEX"
    public static let fiveHour = "5H"
    public static let unavailable = "N/A"
    /// Before a limit's remaining share, short for the cards' "REMAINING": "CLAUDE 5H LEFT 38%" (Ruling R8).
    public static let remaining = "LEFT"
    public static let estimatedPrefix = "~"
    /// A window whose reset has passed, until a new reading arrives. It never contains "WAITING": that is the waiting
    /// count. (The quota card says "awaiting update", `Copy.awaitingUpdate`.)
    public static let awaitingUpdate = "UPDATE DUE"
    public static let waiting = "WAITING"
    public static let working = "WORKING"
    public static let tokensToday = "TOKENS TODAY"
    public static let anthropic = "ANTHROPIC"
    /// Before the time of an Anthropic read from yesterday.
    public static let yesterday = "YESTERDAY"
}
