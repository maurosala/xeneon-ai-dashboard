import Foundation

/// `setup` / `teardown` of Claude Code's `settings.json`: the same edits and status-line handling as
/// `install` / `uninstall` (`ClaudeSettingsPatcher`, `ClaudeSettingsInstaller`), split into a plan and an apply.
public struct ClaudeIntegrationInstaller: AgentIntegrationInstaller {
    private typealias K = ClaudeIntegrationKeys
    public let target = Provider.claude
    private let paths: SourcePaths
    private var file: JSONConfigFile { ClaudeSettingsInstaller.settingsFile(paths) }

    public init(paths: SourcePaths) {
        self.paths = paths
    }

    public func planSetup(hookBinary: String) throws -> ConfigChange? {
        try file.plan(target: target) { ClaudeSettingsPatcher.install(into: $0, hookBinary: hookBinary) }
    }

    /// The status-line warning of `uninstall` has no place here: the diff shows the status line being removed.
    public func planTeardown() throws -> ConfigChange? {
        guard file.exists else { return nil }
        return try file.plan(target: target) { ClaudeSettingsInstaller.uninstalled($0, paths: paths).settings }
    }

    /// A setup always leaves the wrapper status line and a teardown never does, so `change.after` tells which
    /// status-line step goes with it: save the original before writing, or drop the saved copy after.
    public func apply(_ change: ConfigChange) throws {
        let isSetup = try change.after.map(isWrapped) ?? false
        try file.apply(change) { settings in
            if isSetup { try ClaudeSettingsInstaller.saveOriginalStatusLine(of: settings, paths: paths) }
        }
        if !isSetup { try ClaudeSettingsInstaller.removeSavedStatusLine(paths: paths) }
    }

    private func isWrapped(_ text: String) throws -> Bool {
        let settings = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
        return ClaudeSettingsPatcher.isWrapperStatusLine(settings?[K.statusLine])
    }
}
