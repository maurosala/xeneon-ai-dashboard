import Foundation
import Testing
@testable import DashboardCore

/// Temporary source folders and data directory, removed by `cleanUp()`.
struct IngestionSandbox {
    let root: URL
    let paths: SourcePaths
    let store: UsageStore

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ingestion-\(UUID().uuidString)", isDirectory: true)
        paths = SourcePaths(
            claudeProjects: root.appendingPathComponent("claude/projects", isDirectory: true),
            codexSessions: root.appendingPathComponent("codex/sessions", isDirectory: true),
            dataDir: root.appendingPathComponent("data", isDirectory: true),
            claudeSettings: root.appendingPathComponent("settings.json"),
            codexHooks: root.appendingPathComponent("codex/hooks.json"),
            antigravityHooks: root.appendingPathComponent("gemini/config/hooks.json")
        )
        for dir in [paths.claudeProjects, paths.codexSessions, paths.dataDir] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        store = try UsageStore(inMemory: ())
    }

    var claudeTranscript: URL { paths.claudeProjects.appendingPathComponent("-Users-mock-dev-chat/s1.jsonl") }
    var codexRollout: URL { paths.codexSessions.appendingPathComponent("2026/12/08/rollout-2026-12-08T07-41-41-x.jsonl") }

    func write(_ lines: [String], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(lines.map { $0 + "\n" }.joined().utf8).write(to: url)
    }

    func append(_ lines: [String], to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(lines.map { $0 + "\n" }.joined().utf8))
    }

    func total(_ provider: Provider) throws -> Int {
        try store.effectiveTokens(provider: provider, since: .distantPast)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
    }
}

func fixtureLines(_ name: String) throws -> [String] {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "jsonl", subdirectory: "Fixtures"))
    return String(decoding: try Data(contentsOf: url), as: UTF8.self)
        .split(separator: "\n", omittingEmptySubsequences: true)
        .map(String.init)
}

func fixtureData(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "jsonl", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

// Effective tokens in the fixtures: Claude msg A (2 + 88941 + 672) + msg B (3 + 0 + 120); Codex (42463 − 13312 + 277).
let claudeMessageA = 89_615
let claudeMessageB = 123
let codexFixtureTotal = 29_428
let codexSessionId = "00000000-0000-4000-8000-000000000001"
