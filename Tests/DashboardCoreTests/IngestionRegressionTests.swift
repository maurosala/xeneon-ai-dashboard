import Foundation
import Testing
@testable import DashboardCore

@Suite struct IngestionRegressionTests {
    @Test func sameSizeReplacementIsReadExactlyOnce() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("claude-transcript")
        try box.write(lines, to: box.claudeTranscript)
        let service = IngestionService(paths: box.paths, store: box.store)
        _ = try service.ingestAll()
        let before = try box.total(.claude)
        #expect(before == claudeMessageA + claudeMessageB)
        let size = SourceFileScanner.size(of: box.claudeTranscript)
        try FileManager.default.removeItem(at: box.claudeTranscript)
        try box.write(lines.map { $0.replacingOccurrences(of: "msg_01", with: "msg_02") }, to: box.claudeTranscript)
        #expect(SourceFileScanner.size(of: box.claudeTranscript) == size)
        #expect(try service.ingestAll().count == 1)
        #expect(try box.total(.claude) == 2 * before)
        #expect(try service.ingestAll().isEmpty)
    }

    @Test func existingArchiveKeepsOffsetAndDetectsReplacementAfterRestart() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let log = box.paths.hookEvents
        let lines = Array(try fixtureLines("hook-events").prefix(2))
        try box.write(lines, to: log)
        let size = try #require(SourceFileScanner.size(of: log))
        do {
            let legacy = try SQLiteConnection(path: box.paths.database.path)
            try legacy.execute("CREATE TABLE file_offsets(path TEXT PRIMARY KEY, offset INT NOT NULL)")
            try legacy.run("INSERT INTO file_offsets VALUES(?, ?)", [.text(log.path), .int(Int64(size))])
        }
        do {
            let store = try UsageStore(databaseURL: box.paths.database)
            #expect(try store.offset(for: log.path) == size)
            #expect(try IngestionService(paths: box.paths, store: store).ingestAll().isEmpty)
        }
        try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: log, options: .atomic)
        let reopened = try UsageStore(databaseURL: box.paths.database)
        let service = IngestionService(paths: box.paths, store: reopened)
        #expect(try service.ingestAll().count == 2)
        #expect(try service.ingestAll().isEmpty)
    }

    @Test func changedRolloutStartsWithItsOwnSessionMetadata() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("codex-rollout")
        try box.write(Array(lines.prefix(2)), to: box.codexRollout)
        let service = IngestionService(paths: box.paths, store: box.store, readChunkBytes: 64)
        #expect(try service.ingestAll().first?.sessionId == codexSessionId)
        let newID = "00000000-0000-4000-8000-000000000002"
        try FileManager.default.removeItem(at: box.codexRollout)
        try box.write(lines.map { $0.replacingOccurrences(of: codexSessionId, with: newID) }, to: box.codexRollout)
        let events = try service.ingest(.changed([box.codexRollout.path]))
        #expect(events.count == 4)
        #expect(events.allSatisfy { $0.sessionId == newID })
        #expect(try service.ingestAll().isEmpty)
    }

    @Test func hookRotationFailureReturnsCommittedEventsWithoutReplayingOnRetry() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("hook-events")
        try box.write(Array(lines.prefix(2)), to: box.paths.hookEvents)
        let service = IngestionService(paths: box.paths, store: box.store, hookLogRotationBytes: 1)
        service.willRotateHookLog = { throw CocoaError(.fileWriteUnknown) }
        let first = try service.ingestAll()
        #expect(first.map(\.kind) == [.promptSubmitted, .toolStarted("Bash")])
        #expect(service.lastErrors.count == 1)
        try box.append([lines[4]], to: box.paths.hookEvents)
        service.willRotateHookLog = nil
        #expect(try service.ingestAll().map(\.kind) == [.stopped])
        #expect(service.lastErrors.isEmpty)
        #expect(try service.ingestAll().isEmpty)
    }
}
