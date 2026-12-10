/// Fixed values of the `agy usage --json` output (agy 1.5.26) and of the arguments the dashboard runs. Public only
/// for `minimumVersion`, which the app's copy names.
public enum AntigravityCLIKeys {
    // MARK: Binary lookup, in this order (no login-shell PATH)
    static let binaryEnvironmentKey = "AGY_BINARY"
    static let systemBinaryPaths = ["/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
    /// Relative to the home directory.
    static let userBinaryPath = ".local/bin/agy"

    // MARK: Arguments (never a prompt, never `-p`)
    static let usageArguments = ["usage", "--json"]
    static let versionArguments = ["--version"]

    /// Oldest `agy` whose `usage --json` output is known; the one place it is written.
    public static let minimumVersion = "1.5.22"

    // MARK: Envelope keys
    static let status = "status"
    static let successStatus = "SUCCESS"
    static let command = "command"
    static let data = "data"
    static let groups = "groups"
    static let buckets = "buckets"
    static let name = "name"
    static let window = "window"
    static let remainingFraction = "remaining_fraction"
    static let resetTime = "reset_time"

    // MARK: Window spellings. `weekly` and `5h` are observed (agy 1.5.26, 2026-12-10); `five_hour` and `fiveHour`
    // remain unverified spellings (Ruling P3-1).
    static let weeklyWindows: Set<String> = ["weekly"]
    static let fiveHourWindows: Set<String> = ["five_hour", "5h", "fiveHour"]
    static let fiveHourWindowMinutes = 300
    static let weeklyWindowMinutes = 10_080

    static let percentScale: Double = 100
}
