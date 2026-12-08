import Foundation

/// File side of `install` / `uninstall`: backup, original status line storage and settings writing.
/// The edits themselves come from the pure `ClaudeSettingsPatcher`.
public enum ClaudeSettingsInstaller {
    private typealias K = ClaudeIntegrationKeys
    private static let jsonOptions: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    private static let trailingNewline = Data("\n".utf8)

    /// Backs up the settings file once, saves the current status line (unless it is a wrapper, from any path)
    /// and writes the patched settings. A settings file that is not a JSON object is never overwritten.
    public static func install(paths: SourcePaths, hookBinary: String) throws {
        let fileManager = FileManager.default
        let settings = try readSettings(at: paths.claudeSettings)
        if fileManager.fileExists(atPath: paths.claudeSettings.path), !fileManager.fileExists(atPath: paths.claudeSettingsBackup.path) {
            try fileManager.copyItem(at: paths.claudeSettings, to: paths.claudeSettingsBackup)
        }

        let current = settings[K.statusLine]
        if !ClaudeSettingsPatcher.isWrapperStatusLine(current) {
            if let current {
                try fileManager.createDirectory(at: paths.dataDir, withIntermediateDirectories: true)
                let data = try JSONSerialization.data(withJSONObject: current, options: jsonOptions.union(.fragmentsAllowed))
                try data.write(to: paths.originalStatusLine, options: .atomic)
            } else if fileManager.fileExists(atPath: paths.originalStatusLine.path) {
                try fileManager.removeItem(at: paths.originalStatusLine)   // stale: there is no status line to restore
            }
        }

        let patched = ClaudeSettingsPatcher.install(into: settings, hookBinary: hookBinary)
        try writeSettings(patched, to: paths.claudeSettings)
    }

    /// Removes our hooks (from any path), restores the original status line and deletes the saved copy.
    /// The original comes from `original-statusline.json`; when that is missing or unreadable, from the `statusLine`
    /// of the settings backup (`settings.json.edge-dashboard.bak`, which may legitimately have none). When neither
    /// can be read, the wrapper is removed without a replacement and a warning is returned. No settings file: no-op.
    /// - Returns: warnings for the user (printed by the CLI).
    @discardableResult
    public static func uninstall(paths: SourcePaths) throws -> [IntegrationWarning] {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: paths.claudeSettings.path) else { return [] }
        let settings = try readSettings(at: paths.claudeSettings)
        var warnings: [IntegrationWarning] = []
        var original: Any?
        if ClaudeSettingsPatcher.isWrapperStatusLine(settings[K.statusLine]) {
            switch savedStatusLine(paths: paths) {
            case .known(let value): original = value
            case .unknown: warnings.append(.statusLineNotRestored(backupPath: paths.claudeSettingsBackup.path))
            }
        }

        let restored = ClaudeSettingsPatcher.uninstall(from: settings, originalStatusLine: original)
        try writeSettings(restored, to: paths.claudeSettings)
        if fileManager.fileExists(atPath: paths.originalStatusLine.path) {
            try fileManager.removeItem(at: paths.originalStatusLine)
        }
        return warnings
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
        guard FileManager.default.fileExists(atPath: paths.claudeSettingsBackup.path),
              let backup = try? readSettings(at: paths.claudeSettingsBackup) else { return .unknown }
        let backed = backup[K.statusLine]
        return ClaudeSettingsPatcher.isWrapperStatusLine(backed) ? .unknown : .known(backed)
    }

    private static func readSettings(at url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw IntegrationError.invalidSettings(path: url.path)
        }
        return object
    }

    /// Writes through a symlinked settings file (dotfile setups) and keeps the existing permissions.
    private static func writeSettings(_ settings: [String: Any], to url: URL) throws {
        let fileManager = FileManager.default
        let target = url.resolvingSymlinksInPath()
        let permissions = (try? fileManager.attributesOfItem(atPath: target.path))?[.posixPermissions]
        try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = try JSONSerialization.data(withJSONObject: settings, options: jsonOptions)
        data.append(trailingNewline)
        try data.write(to: target, options: .atomic)
        if let permissions {
            try fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path)
        }
    }
}
