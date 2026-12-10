import Foundation

/// Locations of read-only sources, the agent configuration files and the app data directory. Injectable for tests.
public struct SourcePaths: Sendable {
    public let claudeProjects: URL
    public let codexSessions: URL
    public let dataDir: URL
    public let claudeSettings: URL
    public let codexHooks: URL
    public let antigravityHooks: URL
    /// Antigravity's conversation summaries (titles, subagents), read-only; `nil` reads none (the default for paths
    /// built in tests, so they never touch the real DB).
    public let antigravitySummaries: URL?

    public init(
        claudeProjects: URL, codexSessions: URL, dataDir: URL,
        claudeSettings: URL = SourcePaths.defaultClaudeSettings, codexHooks: URL = SourcePaths.defaultCodexHooks,
        antigravityHooks: URL = SourcePaths.defaultAntigravityHooks, antigravitySummaries: URL? = nil
    ) {
        self.claudeProjects = claudeProjects
        self.codexSessions = codexSessions
        self.dataDir = dataDir
        self.claudeSettings = claudeSettings
        self.codexHooks = codexHooks
        self.antigravityHooks = antigravityHooks
        self.antigravitySummaries = antigravitySummaries
    }

    public var database: URL { dataDir.appendingPathComponent(AppConstants.databaseFileName) }
    public var hookEvents: URL { dataDir.appendingPathComponent(AppConstants.hookEventsFileName) }
    public var rotatedHookEvents: URL { URL(fileURLWithPath: hookEvents.path + AppConstants.rotatedLogSuffix) }
    public var claudeLimits: URL { dataDir.appendingPathComponent(AppConstants.claudeLimitsFileName) }
    public var sessionState: URL { dataDir.appendingPathComponent(AppConstants.sessionStateFileName) }
    public var claudeAgentsState: URL { dataDir.appendingPathComponent(AppConstants.claudeAgentsStateFileName) }
    /// The request-text socket (`RequestTextListener`, `RequestTextSender`).
    public var requestSocket: URL { dataDir.appendingPathComponent(AppConstants.requestSocketFileName) }
    public var originalStatusLine: URL { dataDir.appendingPathComponent(AppConstants.originalStatusLineFileName) }
    public var claudeSettingsBackup: URL {
        URL(fileURLWithPath: claudeSettings.path + ClaudeIntegrationKeys.settingsBackupSuffix)
    }
    public var codexHooksBackup: URL {
        URL(fileURLWithPath: codexHooks.path + ClaudeIntegrationKeys.settingsBackupSuffix)
    }
    public var antigravityHooksBackup: URL {
        URL(fileURLWithPath: antigravityHooks.path + ClaudeIntegrationKeys.settingsBackupSuffix)
    }

    private static let home = FileManager.default.homeDirectoryForCurrentUser
    public static let defaultClaudeSettings = home.appendingPathComponent(".claude/settings.json")
    public static let defaultCodexHooks = codexHooks(environment: ProcessInfo.processInfo.environment)
    public static let defaultAntigravityHooks = home
        .appendingPathComponent(AntigravityHooksKeys.hooksDirectory, isDirectory: true)
        .appendingPathComponent(AntigravityHooksKeys.hooksFileName)

    public static let defaultAntigravitySummaries = home.appendingPathComponent(AntigravitySummariesKeys.databasePath)

    public static let standard = SourcePaths(
        claudeProjects: home.appendingPathComponent(".claude/projects", isDirectory: true),
        codexSessions: home.appendingPathComponent(".codex/sessions", isDirectory: true),
        dataDir: home.appendingPathComponent("Library/Application Support/XeneonAIDashboard", isDirectory: true),
        antigravitySummaries: defaultAntigravitySummaries
    )

    /// `standard`, with the test-only overrides `XENEON_AI_DASHBOARD_DATA_DIR`, `XENEON_AI_DASHBOARD_CLAUDE_SETTINGS`,
    /// `XENEON_AI_DASHBOARD_CODEX_HOOKS`, `XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS` and `XENEON_AI_DASHBOARD_ANTIGRAVITY_SUMMARIES`, and
    /// Codex's own `CODEX_HOME`. The only place these environment variables are read.
    public static func resolved(environment: [String: String] = ProcessInfo.processInfo.environment) -> SourcePaths {
        let base = standard
        let dataDir = nonEmpty(environment[ClaudeIntegrationKeys.dataDirEnvironmentKey]).map { URL(fileURLWithPath: $0, isDirectory: true) }
        let settings = nonEmpty(environment[ClaudeIntegrationKeys.claudeSettingsEnvironmentKey]).map { URL(fileURLWithPath: $0) }
        let codexHooks = nonEmpty(environment[CodexHooksKeys.hooksEnvironmentKey]).map { URL(fileURLWithPath: $0) }
        let antigravityHooks = nonEmpty(environment[AntigravityHooksKeys.hooksEnvironmentKey]).map { URL(fileURLWithPath: $0) }
        let summaries = nonEmpty(environment[AntigravitySummariesKeys.databaseEnvironmentKey]).map { URL(fileURLWithPath: $0) }
        return SourcePaths(
            claudeProjects: base.claudeProjects,
            codexSessions: base.codexSessions,
            dataDir: dataDir ?? base.dataDir,
            claudeSettings: settings ?? base.claudeSettings,
            codexHooks: codexHooks ?? Self.codexHooks(environment: environment),
            antigravityHooks: antigravityHooks ?? base.antigravityHooks,
            antigravitySummaries: summaries ?? base.antigravitySummaries
        )
    }

    /// `$CODEX_HOME/hooks.json`, else `~/.codex/hooks.json`.
    private static func codexHooks(environment: [String: String]) -> URL {
        let codexHome = nonEmpty(environment[CodexHooksKeys.codexHomeEnvironmentKey]).map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? home.appendingPathComponent(CodexHooksKeys.defaultCodexHome, isDirectory: true)
        return codexHome.appendingPathComponent(CodexHooksKeys.hooksFileName)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        value.flatMap { $0.isEmpty ? nil : $0 }
    }
}
