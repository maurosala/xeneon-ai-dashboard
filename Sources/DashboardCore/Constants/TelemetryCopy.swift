/// Words and separators of the telemetry line (spec: uppercase, "//"-separated).
public enum TelemetryCopy {
    public static let separator = " // "
    public static let claude = "CLAUDE"
    public static let codex = "CODEX"
    public static let fiveHour = "5H"
    public static let unavailable = "N/D"
    /// Before a limit's remaining share, short for the cards' "RESIDUO": "CLAUDE 5H RES 38%" (Ruling R8).
    public static let remaining = "RES"
    public static let estimatedPrefix = "~"
    /// A window whose reset has passed, until a new reading arrives. Not "IN ATTESA": that is the waiting count.
    public static let awaitingUpdate = "DA AGGIORNARE"
    public static let waiting = "IN ATTESA"
    public static let working = "AL LAVORO"
    public static let tokensToday = "TOKEN OGGI"
    public static let anthropic = "ANTHROPIC"
    /// Before the time of an Anthropic read from yesterday.
    public static let yesterday = "IERI"
}
