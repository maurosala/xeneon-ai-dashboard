import Foundation
import Testing
@testable import DashboardCore

/// Uninstall fallbacks for the original status line (final review A6).
@Suite struct ClaudeSettingsInstallerTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("installer-\(UUID().uuidString)")
    private var paths: SourcePaths {
        SourcePaths(
            claudeProjects: root.appendingPathComponent("projects"), codexSessions: root.appendingPathComponent("codex"),
            dataDir: root.appendingPathComponent("data"), claudeSettings: root.appendingPathComponent("settings.json")
        )
    }
    private let hookBinary = "/opt/edge/xeneon-ai-dashboard-hook"
    private let original: [String: Any] = ["type": "command", "command": "~/.claude/statusline.sh"]

    private func installOver(_ settings: [String: Any]) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: settings).write(to: paths.claudeSettings)
        try ClaudeSettingsInstaller.install(paths: paths, hookBinary: hookBinary)
    }

    private func statusLine() throws -> NSDictionary? {
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: paths.claudeSettings)) as? [String: Any]
        return object?["statusLine"] as? NSDictionary
    }

    @Test func missingSavedStatusLineFallsBackToTheBackup() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try installOver(["statusLine": original])
        try FileManager.default.removeItem(at: paths.originalStatusLine)

        #expect(try ClaudeSettingsInstaller.uninstall(paths: paths).isEmpty)
        #expect(try statusLine() == original as NSDictionary)
    }

    @Test func corruptSavedStatusLineFallsBackToTheBackup() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try installOver(["statusLine": original])
        try Data("{ broken".utf8).write(to: paths.originalStatusLine)

        #expect(try ClaudeSettingsInstaller.uninstall(paths: paths).isEmpty)
        #expect(try statusLine() == original as NSDictionary)
        #expect(!FileManager.default.fileExists(atPath: paths.originalStatusLine.path))
    }

    @Test func backupWithoutStatusLineMeansThereWasNone() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try installOver(["model": "opus"])

        #expect(try ClaudeSettingsInstaller.uninstall(paths: paths).isEmpty)
        #expect(try statusLine() == nil)
    }

    @Test func neitherSourceRemovesTheWrapperWithAWarning() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try installOver(["statusLine": original])
        try FileManager.default.removeItem(at: paths.originalStatusLine)
        try FileManager.default.removeItem(at: paths.claudeSettingsBackup)

        let warnings = try ClaudeSettingsInstaller.uninstall(paths: paths)
        #expect(warnings == [.statusLineNotRestored(backupPath: paths.claudeSettingsBackup.path)])
        #expect(try statusLine() == nil)
    }

    @Test func savedStatusLineWinsOverTheBackup() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try installOver(["statusLine": ["type": "command", "command": "old.sh"]])
        // Changed by the user after the first install, then installed again: the saved copy is the newer one.
        var current = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: paths.claudeSettings)) as? [String: Any])
        current["statusLine"] = original
        try JSONSerialization.data(withJSONObject: current).write(to: paths.claudeSettings)
        try ClaudeSettingsInstaller.install(paths: paths, hookBinary: hookBinary)

        #expect(try ClaudeSettingsInstaller.uninstall(paths: paths).isEmpty)
        #expect(try statusLine() == original as NSDictionary)
    }

    /// An older version wrote the wrapper unguarded: installing over it migrates the command but never saves it as
    /// the user's original, so uninstall still restores the real one.
    @Test func legacyWrapperIsNeverSavedAsTheOriginal() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try installOver(["statusLine": original])
        var current = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: paths.claudeSettings)) as? [String: Any])
        current["statusLine"] = ["type": "command", "command": "'/old place/xeneon-ai-dashboard-hook' statusline"]
        try JSONSerialization.data(withJSONObject: current).write(to: paths.claudeSettings)
        try ClaudeSettingsInstaller.install(paths: paths, hookBinary: hookBinary)

        let saved = try JSONSerialization.jsonObject(with: Data(contentsOf: paths.originalStatusLine)) as? NSDictionary
        #expect(saved == original as NSDictionary)
        let command = try #require(try statusLine()?["command"] as? String)
        #expect(command.hasPrefix("[ -x "))
        #expect(try ClaudeSettingsInstaller.uninstall(paths: paths).isEmpty)
        #expect(try statusLine() == original as NSDictionary)
    }
}
