/// Fixed values for reading `claude agents --json --all`: where the binary is, how it is called, the JSON fields.
public enum ClaudeAgentsKeys {
    // Binary lookup, in this order (no login-shell PATH)
    public static let binaryEnvironmentKey = "CLAUDE_BINARY"
    /// Relative to the home directory.
    public static let userBinaryPath = ".local/bin/claude"
    public static let systemBinaryPaths = ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]

    public static let arguments = ["agents", "--json", "--all"]

    // JSON fields of one entry
    static let pid = "pid"
    static let cwd = "cwd"
    static let kind = "kind"
    static let startedAt = "startedAt"
    static let sessionId = "sessionId"
    static let name = "name"
    static let status = "status"
    static let state = "state"
    static let id = "id"
    static let waitingFor = "waitingFor"

    /// Identity of an entry with neither `sessionId` nor `id`: "pid@startedAt-ms".
    static let processIdentitySeparator = "@"

    // Background commands (`ClaudeBackgroundCommandProbe`)
    /// In the arguments of every Bash tool command: its shell sources a snapshot under `~/.claude/shell-snapshots/`.
    static let shellSnapshotMarker = "/.claude/shell-snapshots/"
    /// Room for children beyond the count first reported, in case some start meanwhile.
    static let childPIDsHeadroom = 16
}
