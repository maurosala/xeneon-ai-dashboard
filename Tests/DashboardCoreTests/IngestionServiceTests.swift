import Foundation
import Testing
@testable import DashboardCore

/// Temporary source folders and data directory, removed by `cleanUp()`.
private struct Sandbox {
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
            claudeSettings: root.appendingPathComponent("settings.json")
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

private func fixtureLines(_ name: String) throws -> [String] {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "jsonl", subdirectory: "Fixtures"))
    return String(decoding: try Data(contentsOf: url), as: UTF8.self)
        .split(separator: "\n", omittingEmptySubsequences: true)
        .map(String.init)
}

private func fixtureData(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "jsonl", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

// Effective tokens in the fixtures: Claude msg A (2 + 88941 + 672) + msg B (3 + 0 + 120); Codex (42463 − 13312 + 277).
private let claudeMessageA = 89_615
private let claudeMessageB = 123
private let codexFixtureTotal = 29_428
private let codexSessionId = "00000000-0000-4000-8000-000000000001"

@Test func ingestingTwiceDoesNotDuplicate() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    try box.write(try fixtureLines("claude-transcript"), to: box.claudeTranscript)
    try box.write(try fixtureLines("codex-rollout"), to: box.codexRollout)

    let service = IngestionService(paths: box.paths, store: box.store)
    let first = try service.ingestAll()
    let second = try service.ingestAll()

    #expect(try box.total(.claude) == claudeMessageA + claudeMessageB)
    #expect(try box.total(.codex) == codexFixtureTotal)
    #expect(!first.isEmpty)
    #expect(second.isEmpty)

    // A fresh service over the same store re-reads nothing either.
    let again = try IngestionService(paths: box.paths, store: box.store).ingestAll()
    #expect(again.isEmpty)
    #expect(try box.total(.claude) == claudeMessageA + claudeMessageB)
}

@Test func smallReadChunksGiveTheSameResult() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    try box.write(try fixtureLines("claude-transcript"), to: box.claudeTranscript)
    try box.write(try fixtureLines("codex-rollout"), to: box.codexRollout)

    // Every fixture line is longer than 64 bytes: one line per chunk, Codex session kept across chunks.
    let service = IngestionService(paths: box.paths, store: box.store, readChunkBytes: 64)
    let events = try service.ingestAll()

    #expect(events.count == 3)
    #expect(try box.total(.claude) == claudeMessageA + claudeMessageB)
    #expect(try box.total(.codex) == codexFixtureTotal)
    // Every piece's offset was stored: nothing is left to read.
    #expect(try service.ingestAll().isEmpty)
    #expect(try box.total(.codex) == codexFixtureTotal)
}

@Test func appendedLinesArePickedUp() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    let lines = try fixtureLines("claude-transcript")
    try box.write(Array(lines.prefix(3)), to: box.claudeTranscript)

    let service = IngestionService(paths: box.paths, store: box.store)
    let first = try service.ingestAll()
    #expect(try box.total(.claude) == claudeMessageA)
    #expect(first.map(\.kind) == [.toolStarted("Bash")])

    try box.append([lines[4]], to: box.claudeTranscript)
    let second = try service.ingestAll()
    #expect(try box.total(.claude) == claudeMessageA + claudeMessageB)
    #expect(second.isEmpty)
}

@Test func codexFileResumedMidwayKeepsSession() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    let lines = try fixtureLines("codex-rollout")
    try box.write(Array(lines.prefix(2)), to: box.codexRollout)

    let first = try IngestionService(paths: box.paths, store: box.store).ingestAll()
    #expect(first.map(\.kind) == [.promptSubmitted])

    try box.append(Array(lines.dropFirst(2)), to: box.codexRollout)
    let resumed = try IngestionService(paths: box.paths, store: box.store).ingestAll()

    #expect(resumed.map(\.kind) == [.stopped])
    #expect(resumed.first?.sessionId == codexSessionId)
    #expect(resumed.first?.project == "mock-project")
    #expect(try box.total(.codex) == codexFixtureTotal)
    // Only the newest observation of the file is kept.
    #expect(try box.store.latestLimits(for: .codex)?.fiveHour?.usedPercent == 2.0)
}

@Test func returnsHookEventsInTimestampOrder() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    try fixtureData("hook-events").write(to: box.paths.hookEvents)
    try box.write(try fixtureLines("claude-transcript"), to: box.claudeTranscript)
    try box.write(try fixtureLines("codex-rollout"), to: box.codexRollout)

    let events = try IngestionService(paths: box.paths, store: box.store).ingestAll()

    // 7 valid hook lines + 1 Claude tool use + 2 Codex activity events.
    #expect(events.count == 10)
    #expect(events.map(\.timestamp) == events.map(\.timestamp).sorted())
    #expect(Set(events.map(\.provider)) == [.claude, .codex])
    let hookEvents = events.filter { $0.sessionId.hasPrefix("11111111-aaaa") || $0.sessionId.hasPrefix("22222222") }
    #expect(hookEvents.first?.kind == .started)
    #expect(hookEvents.last?.kind == .ended)
}

@Test func missingSourcesAreNotErrors() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    try FileManager.default.removeItem(at: box.root)

    let service = IngestionService(paths: box.paths, store: box.store)
    #expect(try service.ingestAll().isEmpty)
    #expect(service.lastErrors.isEmpty)
}

@Test func unreadableFileDoesNotAbortThePass() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    try box.write(try fixtureLines("claude-transcript"), to: box.claudeTranscript)
    let locked = box.paths.claudeProjects.appendingPathComponent("-Users-mock-dev-chat/locked.jsonl")
    try box.write(["{}"], to: locked)
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)

    let service = IngestionService(paths: box.paths, store: box.store)
    let events = try service.ingestAll()

    #expect(events.count == 1)
    #expect(try box.total(.claude) == claudeMessageA + claudeMessageB)
    #expect(service.lastErrors.count == 1)
    #expect(service.lastErrors.first?.contains("locked.jsonl") == true)
}

@Test func throwsWhenNothingCouldBeRead() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    let locked = box.paths.claudeProjects.appendingPathComponent("p/locked.jsonl")
    try box.write(["{}"], to: locked)
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)

    let service = IngestionService(paths: box.paths, store: box.store)
    #expect(throws: IngestionError.self) { try service.ingestAll() }
    #expect(service.lastErrors.count == 1)
}

@Test func unchangedFilesAreNotReopened() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    try box.write(try fixtureLines("claude-transcript"), to: box.claudeTranscript)
    let service = IngestionService(paths: box.paths, store: box.store)
    _ = try service.ingestAll()

    // Same size as the stored offset: an unreadable file is skipped without opening it.
    try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: box.claudeTranscript.path)
    #expect(try service.ingestAll().isEmpty)
    #expect(service.lastErrors.isEmpty)
}

@Test func hookLogIsRotatedAboveThreshold() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    let rotated = box.paths.rotatedHookEvents
    try Data("old rotated\n".utf8).write(to: rotated)
    let hookLines = try fixtureLines("hook-events")
    try box.write(Array(hookLines.prefix(2)), to: box.paths.hookEvents)

    let service = IngestionService(paths: box.paths, store: box.store, hookLogRotationBytes: 100)
    #expect(try service.ingestAll().count == 2)
    #expect(!FileManager.default.fileExists(atPath: box.paths.hookEvents.path))
    #expect(String(decoding: try Data(contentsOf: rotated), as: UTF8.self).hasPrefix(hookLines[0]))
    #expect(try box.store.offset(for: box.paths.hookEvents.path) == 0)

    // The hook recreates the file: its first line is read from offset 0.
    try box.write([hookLines[4]], to: box.paths.hookEvents)
    #expect(try service.ingestAll().map(\.kind) == [.stopped])
}

@Test func hookLogBelowThresholdIsKept() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    try box.write(Array(try fixtureLines("hook-events").prefix(2)), to: box.paths.hookEvents)

    let service = IngestionService(paths: box.paths, store: box.store)
    #expect(try service.ingestAll().count == 2)
    #expect(FileManager.default.fileExists(atPath: box.paths.hookEvents.path))
    #expect(!FileManager.default.fileExists(atPath: box.paths.rotatedHookEvents.path))
}

@Test func claudeLimitsAreReadWhenModified() throws {
    let box = try Sandbox()
    defer { box.cleanUp() }
    func limitsJSON(percent: Int, observedAt: Int) -> Data {
        Data("""
        {"observed_at":\(observedAt),"rate_limits":{"five_hour":{"used_percentage":\(percent),"resets_at":1796733705}}}
        """.utf8)
    }
    let url = box.paths.claudeLimits
    let mtime = Date(timeIntervalSince1970: 1_796_700_000)
    try limitsJSON(percent: 10, observedAt: 1_796_715_000).write(to: url)
    try FileManager.default.setAttributes([.modificationDate: mtime], ofItemAtPath: url.path)

    let service = IngestionService(paths: box.paths, store: box.store)
    _ = try service.ingestAll()
    #expect(try box.store.latestLimits(for: .claude)?.fiveHour?.usedPercent == 10)

    // Same modification date: not re-read.
    try limitsJSON(percent: 20, observedAt: 1_796_716_000).write(to: url)
    try FileManager.default.setAttributes([.modificationDate: mtime], ofItemAtPath: url.path)
    _ = try service.ingestAll()
    #expect(try box.store.latestLimits(for: .claude)?.fiveHour?.usedPercent == 10)

    // New modification date: re-read.
    try FileManager.default.setAttributes([.modificationDate: mtime.addingTimeInterval(60)], ofItemAtPath: url.path)
    _ = try service.ingestAll()
    #expect(try box.store.latestLimits(for: .claude)?.fiveHour?.usedPercent == 20)
}

/// Manual check on the real logs (brief Step 5). Sources are only read; the database and the
/// copies of the data files live in a temporary directory. Enable locally, never commit enabled.
@Test(.disabled("manual")) func ingestRealLogs() throws {
    let temp = FileManager.default.temporaryDirectory
        .appendingPathComponent("ingestion-real-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    let real = SourcePaths.standard
    let paths = SourcePaths(
        claudeProjects: real.claudeProjects, codexSessions: real.codexSessions,
        dataDir: temp, claudeSettings: temp.appendingPathComponent("settings.json"))
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    for (source, copy) in [(real.hookEvents, paths.hookEvents), (real.claudeLimits, paths.claudeLimits)]
    where FileManager.default.fileExists(atPath: source.path) {
        try FileManager.default.copyItem(at: source, to: copy)
    }
    let store = try UsageStore(databaseURL: paths.database)
    let service = IngestionService(paths: paths, store: store)

    let clock = ContinuousClock()
    var events: [SessionEvent] = []
    let firstPass = try clock.measure { events = try service.ingestAll() }
    let secondPass = try clock.measure { _ = try service.ingestAll() }

    let now = Date()
    var machine = SessionStateMachine()
    events.forEach { machine.apply($0) }
    let state = try DashboardStateBuilder(store: store, calendar: .current).build(sessions: machine.snapshots(at: now), now: now)
    let connection = try SQLiteConnection(path: paths.database.path)
    let records = try connection.query("SELECT COUNT(*) FROM usage", row: { $0.int(0) }).first ?? 0
    let files = try connection.query("SELECT COUNT(*) FROM file_offsets", row: { $0.int(0) }).first ?? 0

    print("""
    [ingestRealLogs] first pass: \(firstPass), second pass: \(secondPass)
    [ingestRealLogs] files with offsets: \(files), usage records: \(records), events: \(events.count)
    [ingestRealLogs] todayTotal: \(state.todayTotal), recent sessions: \(state.sessions.count) \
    (waiting \(state.waitingCount), working \(state.workingCount))
    [ingestRealLogs] claude today: \(state.daily.last?.byProvider[.claude] ?? 0), codex today: \(state.daily.last?.byProvider[.codex] ?? 0)
    [ingestRealLogs] limits: \(String(describing: try store.latestLimits(for: .claude))) / \(String(describing: try store.latestLimits(for: .codex)))
    [ingestRealLogs] non-fatal errors: \(service.lastErrors.count) \(service.lastErrors.prefix(3))
    """)
}
