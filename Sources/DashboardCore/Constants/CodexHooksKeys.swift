import Foundation

/// Fixed values of the Codex `hooks.json` integration: file location, handler keys and timeouts.
enum CodexHooksKeys {
    // Location: `$CODEX_HOME/hooks.json`, else `~/.codex/hooks.json`
    static let codexHomeEnvironmentKey = "CODEX_HOME"
    static let defaultCodexHome = ".codex"
    static let hooksFileName = "hooks.json"
    /// Test-only override, read by `SourcePaths.resolved(environment:)`.
    static let hooksEnvironmentKey = "EDGE_DASHBOARD_CODEX_HOOKS"

    // hooks.json: `{"hooks": {"<Event>": [{"hooks": [<handler>]}]}}`
    static let hooks = "hooks"
    static let type = "type"
    static let command = "command"
    static let commandType = "command"
    static let async = "async"
    /// Handler timeout key, in seconds. Codex docs say `timeout`; swap here if `hooks/list` rejects it.
    static let timeout = "timeout"
    static let asyncTimeoutSeconds = 5
    /// `SessionEnd` runs synchronously, so Codex waits for it: shorter.
    static let sessionEndTimeoutSeconds = 3
}
