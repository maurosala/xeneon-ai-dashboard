import Foundation
import Testing
@testable import DashboardCore

@Test func effectiveTotalExcludesCacheReads() {
    let claude = TokenUsage(input: 2, cacheCreation: 1677, cacheRead: 166237, output: 421, reasoning: 219)
    #expect(claude.effectiveTotal == 2100)   // 2 + 1677 + 421; reasoning already included in output
}

@Test func standardPathsDeriveDataFilesFromConstants() {
    let paths = SourcePaths.standard
    #expect(paths.database.lastPathComponent == AppConstants.databaseFileName)
    #expect(paths.hookEvents.deletingLastPathComponent() == paths.dataDir)
    #expect(paths.claudeLimits.lastPathComponent == AppConstants.claudeLimitsFileName)
    #expect(paths.claudeProjects.path.hasSuffix("/.claude/projects"))
    #expect(paths.codexSessions.path.hasSuffix("/.codex/sessions"))
    #expect(paths.dataDir.path.hasSuffix("/Library/Application Support/XeneonAIDashboard"))
    #expect(paths.claudeSettings.path.hasSuffix("/.claude/settings.json"))
    #expect(paths.claudeSettingsBackup.path == paths.claudeSettings.path + ".xeneon-ai-dashboard.bak")
    #expect(paths.originalStatusLine.deletingLastPathComponent() == paths.dataDir)
    #expect(paths.codexHooksBackup.path == paths.codexHooks.path + ".xeneon-ai-dashboard.bak")
}

@Test func antigravityHooksDefaultsToTheGlobalFileThenTheOverride() {
    let home = FileManager.default.homeDirectoryForCurrentUser
    #expect(SourcePaths.resolved(environment: [:]).antigravityHooks == home.appendingPathComponent(".gemini/config/hooks.json"))
    #expect(SourcePaths.resolved(environment: ["XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS": ""]).antigravityHooks.path.hasSuffix("/.gemini/config/hooks.json"))
    let overridden = SourcePaths.resolved(environment: ["XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS": "/tmp/agy-hooks.json"])
    #expect(overridden.antigravityHooks.path == "/tmp/agy-hooks.json")
    #expect(overridden.antigravityHooksBackup.path == "/tmp/agy-hooks.json.xeneon-ai-dashboard.bak")
}

@Test func codexHooksFollowsCodexHomeThenTheOverride() {
    let home = FileManager.default.homeDirectoryForCurrentUser
    #expect(SourcePaths.resolved(environment: [:]).codexHooks == home.appendingPathComponent(".codex/hooks.json"))
    #expect(SourcePaths.resolved(environment: ["CODEX_HOME": ""]).codexHooks == home.appendingPathComponent(".codex/hooks.json"))
    #expect(SourcePaths.resolved(environment: ["CODEX_HOME": "/tmp/codex-home"]).codexHooks.path == "/tmp/codex-home/hooks.json")
    let overridden = SourcePaths.resolved(environment: ["CODEX_HOME": "/tmp/codex-home", "XENEON_AI_DASHBOARD_CODEX_HOOKS": "/tmp/edge-hooks.json"])
    #expect(overridden.codexHooks.path == "/tmp/edge-hooks.json")
}

@Test func resolvedPathsApplyEnvironmentOverrides() {
    let overridden = SourcePaths.resolved(environment: [
        "XENEON_AI_DASHBOARD_DATA_DIR": "/tmp/edge-data",
        "XENEON_AI_DASHBOARD_CLAUDE_SETTINGS": "/tmp/edge-settings.json",
    ])
    #expect(overridden.dataDir.path == "/tmp/edge-data")
    #expect(overridden.claudeSettings.path == "/tmp/edge-settings.json")
    #expect(overridden.claudeProjects == SourcePaths.standard.claudeProjects)

    let blank = SourcePaths.resolved(environment: ["XENEON_AI_DASHBOARD_DATA_DIR": "", "XENEON_AI_DASHBOARD_CLAUDE_SETTINGS": ""])
    #expect(blank.dataDir == SourcePaths.standard.dataDir)
    #expect(blank.claudeSettings == SourcePaths.standard.claudeSettings)
}

@Test func sessionSnapshotIdCombinesProviderAndSession() {
    let snapshot = SessionSnapshot(provider: .codex, sessionId: "abc", project: "p", state: .working(since: .distantPast), lastAction: nil)
    #expect(snapshot.id == "codex:abc")
}
