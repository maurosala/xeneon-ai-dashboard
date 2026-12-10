/// `setup` / `teardown` of Antigravity's global `hooks.json` (`SourcePaths.antigravityHooks`, shared by App, CLI and
/// IDE). The edits come from the pure `AntigravityHooksPatcher`; a file left empty by teardown is deleted (a
/// symlinked one is emptied through the link instead). A key `xeneon-ai-dashboard` that is not an object is refused.
public struct AntigravityHooksInstaller: AgentIntegrationInstaller {
    public let target = Provider.antigravity
    private let file: JSONConfigFile

    public init(paths: SourcePaths) {
        file = JSONConfigFile(url: paths.antigravityHooks, backup: paths.antigravityHooksBackup)
    }

    public func planSetup(hookBinary: String) throws -> ConfigChange? {
        try file.plan(target: target) { AntigravityHooksPatcher.install(into: try validated($0), hookBinary: hookBinary) }
    }

    public func planTeardown() throws -> ConfigChange? {
        guard file.exists else { return nil }
        return try file.plan(target: target, deletesWhen: AntigravityHooksPatcher.isEmpty) {
            AntigravityHooksPatcher.uninstall(from: try validated($0))
        }
    }

    public func apply(_ change: ConfigChange) throws {
        try file.apply(change)
    }

    private func validated(_ config: [String: Any]) throws -> [String: Any] {
        guard !AntigravityHooksPatcher.hasInvalidEntry(config) else { throw IntegrationError.invalidSettings(path: file.url.path) }
        return config
    }
}
