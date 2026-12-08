import Foundation

/// File side of `install` / `uninstall`: backup, original status line storage and settings writing.
/// The edits themselves come from the pure `ClaudeSettingsPatcher`.
public enum ClaudeSettingsInstaller {
    private typealias K = ClaudeIntegrationKeys
    private static let jsonOptions: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    private static let trailingNewline = Data("\n".utf8)

    /// Backs up the settings file once, saves the current status line (unless it is already our wrapper)
    /// and writes the patched settings. A settings file that is not a JSON object is never overwritten.
    public static func install(paths: SourcePaths, hookBinary: String) throws {
        let fileManager = FileManager.default
        let settings = try readSettings(at: paths.claudeSettings)
        if fileManager.fileExists(atPath: paths.claudeSettings.path), !fileManager.fileExists(atPath: paths.claudeSettingsBackup.path) {
            try fileManager.copyItem(at: paths.claudeSettings, to: paths.claudeSettingsBackup)
        }

        let current = settings[K.statusLine]
        if !ClaudeSettingsPatcher.isWrapperStatusLine(current, hookBinary: hookBinary) {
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

    /// Removes our hooks, restores the saved status line and deletes the saved copy. No settings file: no-op.
    public static func uninstall(paths: SourcePaths, hookBinary: String) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: paths.claudeSettings.path) else { return }
        let settings = try readSettings(at: paths.claudeSettings)
        let original = (try? Data(contentsOf: paths.originalStatusLine))
            .flatMap { try? JSONSerialization.jsonObject(with: $0, options: [.fragmentsAllowed]) }

        let restored = ClaudeSettingsPatcher.uninstall(from: settings, hookBinary: hookBinary, originalStatusLine: original)
        try writeSettings(restored, to: paths.claudeSettings)
        if fileManager.fileExists(atPath: paths.originalStatusLine.path) {
            try fileManager.removeItem(at: paths.originalStatusLine)
        }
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
