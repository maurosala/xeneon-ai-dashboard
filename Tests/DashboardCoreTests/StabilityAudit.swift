import Foundation
import Testing
@testable import DashboardCore

@Suite struct StabilityAudit {
    @Test func rewriteWithoutChangingInode() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("claude-transcript")
        let log = box.claudeTranscript
        try box.write(lines, to: log)
        let service = try IngestionService(paths: box.paths, store: UsageStore(databaseURL: box.paths.database))
        _ = try service.ingestAll()
        let before = claudeMessageA + claudeMessageB
        let original = try SourceFileScanner.File(url: log)
        let data = Data((lines.joined(separator: "\n") + "\n").replacingOccurrences(of: "msg_01", with: "msg_02").utf8)
        let handle = try FileHandle(forWritingTo: log)
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: data)
        try handle.close()
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: log.path)
        let updated = try SourceFileScanner.File(url: log)
        try #require(original.identity == updated.identity && original.size == updated.size)
        let reopened = try UsageStore(databaseURL: box.paths.database)
        let restarted = IngestionService(paths: box.paths, store: reopened)
        #expect(try restarted.ingest(.changed([log.path])).count == 1)
        #expect(try restarted.ingestAll().isEmpty)
        let after = try reopened.effectiveTokens(provider: .claude, since: .distantPast)
        #expect(after == before * 2)
    }

    @Test func resetFailsAfterSuccessfulRename() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("hook-events")
        try box.write(Array(lines.prefix(2)), to: box.paths.hookEvents)
        let store = try UsageStore(databaseURL: box.paths.database)
        let db = try SQLiteConnection(path: box.paths.database.path)
        try db.execute("CREATE TRIGGER fail_reset BEFORE UPDATE OF offset ON file_offsets WHEN NEW.offset = 0 BEGIN SELECT RAISE(ABORT, 'simulated failure'); END;")
        let service = IngestionService(paths: box.paths, store: store, hookLogRotationBytes: 1)
        service.willRotateHookLog = { try box.append([lines[4]], to: box.paths.hookEvents) }
        let first = try service.ingestAll()
        try #require(service.lastErrors.count == 1)
        try #require(try String(contentsOf: box.paths.rotatedHookEvents, encoding: .utf8).contains(lines[4]))
        try db.execute("DROP TRIGGER fail_reset;")
        let retry = try IngestionService(paths: box.paths, store: store).ingestAll()
        let delivered = (first + retry).map(\.kind)
        #expect(delivered == [.promptSubmitted, .toolStarted("Bash"), .stopped])
    }

    @Test func replacementBetweenReadAndRotation() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("hook-events")
        try box.write(Array(lines.prefix(2)), to: box.paths.hookEvents)
        let service = IngestionService(paths: box.paths, store: box.store, hookLogRotationBytes: 1)
        service.willRotateHookLog = {
            try Data(([lines[4],lines[0],lines[1]].joined(separator: "\n") + "\n").utf8)
                .write(to: box.paths.hookEvents, options: .atomic)
        }
        let first = try service.ingestAll()
        service.willRotateHookLog = nil
        let retry = try service.ingestAll()
        let delivered = (first + retry).map(\.kind)
        #expect(delivered.contains(.stopped))
    }
}
