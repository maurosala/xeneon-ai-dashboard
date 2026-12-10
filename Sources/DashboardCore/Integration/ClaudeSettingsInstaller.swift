import Foundation

/// File side of `install` / `uninstall`: backup, original status line storage and settings writing, on
/// `JSONConfigFile`. The edits themselves come from the pure `ClaudeSettingsPatcher`; `ClaudeIntegrationInstaller`
/// reuses the status-line steps for `setup` / `teardown`.
public enum ClaudeSettingsInstaller {
    private typealias K = ClaudeIntegrationKeys
    private static let statusLineOptions: JSONSerialization.WritingOptions = [
        .prettyPrinted, .sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed,
    ]

    /// Backs up the settings file once, saves the current status line (unless it is a wrapper, from any path)
    /// and writes the patched settings. A settings file that is not a JSON object is never overwritten.
    public static func install(paths: SourcePaths, hookBinary: String) throws {
        let file = settingsFile(paths)
        let settings = try file.readObject()
        try file.backUpOnce()
        try saveOriginalStatusLine(of: settings, paths: paths)
        try file.write(ClaudeSettingsPatcher.install(into: settings, hookBinary: hookBinary))
    }

    /// Removes our hooks (from any path), restores the original status line and deletes the saved copy.
    /// The original comes from `original-statusline.json`; when that is missing or unreadable, from the `statusLine`
    /// of the settings backup (`settings.json.xeneon-ai-dashboard.bak`, which may legitimately have none). When neither
    /// can be read, the wrapper is removed without a replacement and a warning is returned. No settings file: no-op.
    /// - Returns: warnings for the user (printed by the CLI).
    @discardableResult
    public static func uninstall(paths: SourcePaths) throws -> [IntegrationWarning] {
        let file = settingsFile(paths)
        guard file.exists else { return [] }
        let (restored, warnings) = uninstalled(try file.readObject(), paths: paths)
        try file.write(restored)
        try removeSavedStatusLine(paths: paths)
        return warnings
    }

    // MARK: - Steps shared with ClaudeIntegrationInstaller

    static func settingsFile(_ paths: SourcePaths) -> JSONConfigFile {
        JSONConfigFile(url: paths.claudeSettings, backup: paths.claudeSettingsBackup)
    }

    /// Saves `settings`' status line for uninstall, unless it is a wrapper; with none, removes a stale saved copy.
    static func saveOriginalStatusLine(of settings: [String: Any], paths: SourcePaths) throws {
        let fileManager = FileManager.default
        let current = settings[K.statusLine]
        guard !ClaudeSettingsPatcher.isWrapperStatusLine(current) else { return }
        if let current {
            try fileManager.createDirectory(at: paths.dataDir, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: current, options: statusLineOptions)
            try data.write(to: paths.originalStatusLine, options: .atomic)
        } else if fileManager.fileExists(atPath: paths.originalStatusLine.path) {
            try fileManager.removeItem(at: paths.originalStatusLine)   // stale: there is no status line to restore
        }
    }

    /// `settings` without our entries, with the original status line put back when the current one is a wrapper.
    static func uninstalled(_ settings: [String: Any], paths: SourcePaths) -> (settings: [String: Any], warnings: [IntegrationWarning]) {
        var warnings: [IntegrationWarning] = []
        var original: Any?
        if ClaudeSettingsPatcher.isWrapperStatusLine(settings[K.statusLine]) {
            switch savedStatusLine(paths: paths) {
            case .known(let value): original = value
            case .unknown: warnings.append(.statusLineNotRestored(backupPath: paths.claudeSettingsBackup.path))
            }
        }
        return (ClaudeSettingsPatcher.uninstall(from: settings, originalStatusLine: original), warnings)
    }

    static func removeSavedStatusLine(paths: SourcePaths) throws {
        if FileManager.default.fileExists(atPath: paths.originalStatusLine.path) {
            try FileManager.default.removeItem(at: paths.originalStatusLine)
        }
    }

    /// The status line saved at install time; `.known(nil)` means there was none.
    private enum SavedStatusLine {
        case known(Any?)
        case unknown
    }

    private static func savedStatusLine(paths: SourcePaths) -> SavedStatusLine {
        if let data = try? Data(contentsOf: paths.originalStatusLine),
           let saved = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
           !(saved is NSNull), !ClaudeSettingsPatcher.isWrapperStatusLine(saved) {
            return .known(saved)
        }
        guard let data = try? Data(contentsOf: paths.claudeSettingsBackup),
              let backup = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return .unknown }
        let backed = backup[K.statusLine]
        return ClaudeSettingsPatcher.isWrapperStatusLine(backed) ? .unknown : .known(backed)
    }
}
