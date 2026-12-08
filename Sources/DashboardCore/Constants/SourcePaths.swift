import Foundation

/// Locations of read-only sources, the Claude Code settings file and the app data directory. Injectable for tests.
public struct SourcePaths: Sendable {
    public let claudeProjects: URL
    public let codexSessions: URL
    public let dataDir: URL
    public let claudeSettings: URL

    public init(claudeProjects: URL, codexSessions: URL, dataDir: URL, claudeSettings: URL = SourcePaths.defaultClaudeSettings) {
        self.claudeProjects = claudeProjects
        self.codexSessions = codexSessions
        self.dataDir = dataDir
        self.claudeSettings = claudeSettings
    }

    public var database: URL { dataDir.appendingPathComponent(AppConstants.databaseFileName) }
    public var hookEvents: URL { dataDir.appendingPathComponent(AppConstants.hookEventsFileName) }
    public var rotatedHookEvents: URL { URL(fileURLWithPath: hookEvents.path + AppConstants.rotatedLogSuffix) }
    public var claudeLimits: URL { dataDir.appendingPathComponent(AppConstants.claudeLimitsFileName) }
    public var sessionState: URL { dataDir.appendingPathComponent(AppConstants.sessionStateFileName) }
    public var claudeAgentsState: URL { dataDir.appendingPathComponent(AppConstants.claudeAgentsStateFileName) }
    public var originalStatusLine: URL { dataDir.appendingPathComponent(AppConstants.originalStatusLineFileName) }
    public var claudeSettingsBackup: URL {
        URL(fileURLWithPath: claudeSettings.path + ClaudeIntegrationKeys.settingsBackupSuffix)
    }

    private static let home = FileManager.default.homeDirectoryForCurrentUser
    public static let defaultClaudeSettings = home.appendingPathComponent(".claude/settings.json")

    public static let standard = SourcePaths(
        claudeProjects: home.appendingPathComponent(".claude/projects", isDirectory: true),
        codexSessions: home.appendingPathComponent(".codex/sessions", isDirectory: true),
        dataDir: home.appendingPathComponent("Library/Application Support/EdgeDashboard", isDirectory: true)
    )

    /// `standard`, with the test-only overrides `EDGE_DASHBOARD_DATA_DIR` and `EDGE_DASHBOARD_CLAUDE_SETTINGS`.
    /// The only place these environment variables are read.
    public static func resolved(environment: [String: String] = ProcessInfo.processInfo.environment) -> SourcePaths {
        let base = standard
        func override(_ key: String) -> String? { environment[key].flatMap { $0.isEmpty ? nil : $0 } }
        let dataDir = override(ClaudeIntegrationKeys.dataDirEnvironmentKey).map { URL(fileURLWithPath: $0, isDirectory: true) }
        let settings = override(ClaudeIntegrationKeys.claudeSettingsEnvironmentKey).map { URL(fileURLWithPath: $0) }
        return SourcePaths(
            claudeProjects: base.claudeProjects,
            codexSessions: base.codexSessions,
            dataDir: dataDir ?? base.dataDir,
            claudeSettings: settings ?? base.claudeSettings
        )
    }
}
