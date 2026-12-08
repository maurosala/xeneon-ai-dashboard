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
    #expect(paths.dataDir.path.hasSuffix("/Library/Application Support/EdgeDashboard"))
}

@Test func sessionSnapshotIdCombinesProviderAndSession() {
    let snapshot = SessionSnapshot(provider: .codex, sessionId: "abc", project: "p", state: .working(since: .distantPast), lastAction: nil)
    #expect(snapshot.id == "codex:abc")
}
