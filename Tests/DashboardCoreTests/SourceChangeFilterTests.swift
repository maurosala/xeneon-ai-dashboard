import Foundation
import Testing
@testable import DashboardCore

@Suite struct SourceChangeFilterTests {
    private let paths = SourcePaths(
        claudeProjects: URL(fileURLWithPath: "/Users/me/.claude/projects", isDirectory: true),
        codexSessions: URL(fileURLWithPath: "/Users/me/.codex/sessions", isDirectory: true),
        dataDir: URL(fileURLWithPath: "/Users/me/data", isDirectory: true),
        claudeSettings: URL(fileURLWithPath: "/Users/me/.claude/settings.json")
    )

    @Test func transcriptsRolloutsAndDataFilesAreRelevant() {
        let filter = SourceChangeFilter(paths: paths)
        #expect(filter.isRelevant("/Users/me/.claude/projects/-Users-me-dev-x/abc.jsonl"))
        #expect(filter.isRelevant("/Users/me/.codex/sessions/2026/12/08/rollout-2026-12-08T07-41-41-x.jsonl"))
        #expect(filter.isRelevant("/Users/me/data/hook-events.jsonl"))
        #expect(filter.isRelevant("/Users/me/data/claude-limits.json"))
    }

    @Test func ownDatabaseAndOtherFilesAreIgnored() {
        let filter = SourceChangeFilter(paths: paths)
        #expect(!filter.isRelevant("/Users/me/data/dashboard.sqlite"))
        #expect(!filter.isRelevant("/Users/me/data/dashboard.sqlite-wal"))
        #expect(!filter.isRelevant("/Users/me/data/hook-events.jsonl.1"))
        #expect(!filter.isRelevant("/Users/me/.codex/sessions/2026/12/08/history.jsonl"))
        #expect(!filter.isRelevant("/Users/me/.claude/projects/-Users-me-dev-x/notes.txt"))
        #expect(!filter.isRelevant("/Users/me/.claude/projects-other/a.jsonl"))
    }

    @Test func symlinkedRootsMatchTheRealPathsFSEventsReports() throws {
        // The temporary directory lives under /var, a symlink to /private/var.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("filter-\(UUID().uuidString)", isDirectory: true)
        let projects = root.appendingPathComponent("projects", isDirectory: true)
        try FileManager.default.createDirectory(at: projects, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let filter = SourceChangeFilter(paths: SourcePaths(
            claudeProjects: projects, codexSessions: root.appendingPathComponent("codex"), dataDir: root.appendingPathComponent("data")
        ))
        let real = SourceChangeFilter.realPath(projects.path)
        #expect(real != projects.path)
        #expect(filter.isRelevant(real + "/x/s.jsonl"))
        #expect(filter.isRelevant(projects.path + "/x/s.jsonl"))
    }
}
