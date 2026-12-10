import Foundation

/// Fixed values for the Claude Code integration: hook lines, status-line stdin, settings.json and the CLI.
public enum ClaudeIntegrationKeys {
    // CLI executable and subcommands
    public static let executableName = "edge-dashboard-hook"
    public static let hookSubcommand = "hook"
    public static let statusLineSubcommand = "statusline"
    public static let installSubcommand = "install"
    public static let uninstallSubcommand = "uninstall"

    // Guard around every command written into settings.json / hooks.json (run through `/bin/sh -c`):
    // `[ -x <bin> ] || exit 0; exec <bin> <arguments>`, a silent success once the binary is gone.
    static let commandGuardOpening = "[ -x"
    static let commandGuardClosing = "] || exit 0; exec"
    // With a missing-binary line (Antigravity, Ruling F-1), the guard prints it instead of nothing:
    // `[ -x <bin> ] || { printf '%s\n' '<line>'; exit 0; }; exec <bin> <arguments>`.
    static let commandGuardLineOpening = "] || { printf '%s\\n'"
    static let commandGuardLineClosing = "; exit 0; }; exec"

    // Lines appended to hook-events.jsonl
    static let lineTimestamp = "ts"
    static let lineEvent = "event"
    static let linePayload = "payload"
    static let lineSeparator: UInt8 = 0x0A

    // Hook payload
    static let permissionKeyword = "permission"
    static let permissionNotificationType = "permission_prompt"
    /// The only payload fields kept in `hook-events.jsonl` (Ruling R7): prompts and tool inputs are never stored,
    /// nor is `reason`, which on a Codex `PermissionRequest` may quote commands or paths (Ruling R6 of phase 2).
    static let keptPayloadFields: Set<String> = [
        "session_id", "cwd", "hook_event_name", "tool_name", "message", "notification_type", "agent_id",
        "turn_id", "source", "agent_type",
    ]

    // Status-line stdin and the saved claude-limits.json
    static let rateLimits = "rate_limits"
    static let observedAt = "observed_at"
    static let fiveHourWindow = "five_hour"
    static let sevenDayWindow = "seven_day"
    static let usedPercentage = "used_percentage"
    static let resetsAt = "resets_at"

    // settings.json
    static let hooks = "hooks"
    static let statusLine = "statusLine"
    static let type = "type"
    static let command = "command"
    static let timeout = "timeout"
    static let padding = "padding"
    static let commandType = "command"
    static let hookTimeoutSeconds = 5
    static let settingsBackupSuffix = ".edge-dashboard.bak"

    // Original status-line command
    static let shellPath = "/bin/sh"
    static let shellCommandFlag = "-c"
    static let statusLineTimeout: TimeInterval = 2
    static let statusLineKillGrace: TimeInterval = 0.2
    /// Set for the original status-line command: a nested `statusline` seeing it never relays again.
    static let relayMarkerEnvironmentKey = "EDGE_DASHBOARD_STATUSLINE_RELAY"
    static let relayMarkerValue = "1"

    // Test-only overrides, read by `SourcePaths.resolved(environment:)`
    static let dataDirEnvironmentKey = "EDGE_DASHBOARD_DATA_DIR"
    static let claudeSettingsEnvironmentKey = "EDGE_DASHBOARD_CLAUDE_SETTINGS"
}
