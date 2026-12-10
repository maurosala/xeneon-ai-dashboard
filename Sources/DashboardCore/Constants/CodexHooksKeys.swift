import Foundation

/// Fixed values of the Codex `hooks.json` integration: file location, handler keys and timeouts.
enum CodexHooksKeys {
    // Location: `$CODEX_HOME/hooks.json`, else `~/.codex/hooks.json`
    static let codexHomeEnvironmentKey = "CODEX_HOME"
    static let defaultCodexHome = ".codex"
    static let hooksFileName = "hooks.json"
    /// Test-only override, read by `SourcePaths.resolved(environment:)`.
    static let hooksEnvironmentKey = "XENEON_AI_DASHBOARD_CODEX_HOOKS"

    // hooks.json: `{"hooks": {"<Event>": [{"hooks": [<handler>]}]}}`
    static let hooks = "hooks"
    static let type = "type"
    static let command = "command"
    static let commandType = "command"
    static let async = "async"
    /// Handler timeout key, in seconds. Verified on Codex 0.174 via `hooks/list`: `"timeout"` is accepted (it maps
    /// to `timeoutSec`); a `timeoutSec` key is silently ignored.
    static let timeout = "timeout"
    static let asyncTimeoutSeconds = 5
    /// Codex clamps the `SessionEnd` and `Interrupt` handler timeouts to 3 s (verified on 0.174 via `hooks/list`);
    /// asking for more only logs a "clamping" warning.
    static let cappedTimeoutSeconds = 3
    /// Events whose timeout Codex caps at `cappedTimeoutSeconds`.
    static let cappedTimeoutEvents: Set<CodexHookEvent> = [.sessionEnd, .interrupt]

    // MARK: Values the mapping reads
    /// The tool Codex runs while it waits for an approval: verified live on 0.174, it sends `PreToolUse` with it (and
    /// no `PermissionRequest`), then `PostToolUse` once the user answered.
    static let requestPermissionsTool = "request_permissions"
}
