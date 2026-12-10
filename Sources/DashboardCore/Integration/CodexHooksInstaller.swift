/// `setup` / `teardown` of Codex's `hooks.json` (`SourcePaths.codexHooks`). The edits come from the pure
/// `CodexHooksPatcher`; a file left with nothing but our hooks is deleted by teardown (a symlinked one is
/// emptied through the link instead).
public struct CodexHooksInstaller: AgentIntegrationInstaller {
    public let target = Provider.codex
    private let file: JSONConfigFile

    public init(paths: SourcePaths) {
        file = JSONConfigFile(url: paths.codexHooks, backup: paths.codexHooksBackup)
    }

    public func planSetup(hookBinary: String) throws -> ConfigChange? {
        try file.plan(target: target) { CodexHooksPatcher.install(into: $0, hookBinary: hookBinary) }
    }

    public func planTeardown() throws -> ConfigChange? {
        guard file.exists else { return nil }
        return try file.plan(target: target, deletesWhen: CodexHooksPatcher.isEmpty, edit: CodexHooksPatcher.uninstall)
    }

    public func apply(_ change: ConfigChange) throws {
        try file.apply(change)
    }
}
