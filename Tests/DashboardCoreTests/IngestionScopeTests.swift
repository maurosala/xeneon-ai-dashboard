import Foundation
import Testing
@testable import DashboardCore

private let lineTime = "2026-12-08T10:45:00.000Z"

private func assistantLine(_ id: String, session: String = "s1", output: Int = 1, tool: String? = nil, sidechain: Bool = false) -> String {
    let content = tool.map { #"[{"type":"tool_use","id":"t","name":"\#($0)","input":{}}]"# } ?? #"[{"type":"text","text":"x"}]"#
    return #"{"type":"assistant","isSidechain":\#(sidechain),"timestamp":"\#(lineTime)","sessionId":"\#(session)","cwd":"/Users/mock/dev/p","message":{"id":"\#(id)","content":\#(content),"usage":{"input_tokens":0,"output_tokens":\#(output)}}}"#
}

private func hookLine(_ event: String, ts: Double = 1_796_715_700, extra: String = "") -> String {
    #"{"ts":\#(ts),"event":"\#(event)","payload":{"session_id":"s1","cwd":"/a/p"\#(extra)}}"#
}

@Suite struct IngestionScopeTests {
    private func transcript(_ box: IngestionSandbox, _ name: String) -> URL {
        box.paths.claudeProjects.appendingPathComponent("-Users-mock-dev-p/\(name).jsonl")
    }

    @Test func changedPathIngestReadsOnlyThatFile() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let (a, b) = (transcript(box, "a"), transcript(box, "b"))
        try box.write([assistantLine("a1")], to: a)
        try box.write([assistantLine("b1")], to: b)
        let service = IngestionService(paths: box.paths, store: box.store)
        _ = try service.ingestAll()

        try box.append([assistantLine("a2", output: 10, tool: "Edit")], to: a)
        try box.append([assistantLine("b2", output: 100, tool: "Read")], to: b)
        let events = try service.ingest(.changed([a.path]))

        #expect(events.map(\.kind) == [.toolStarted("Edit")])
        #expect(try box.total(.claude) == 1 + 1 + 10)
        #expect(try service.ingest(.changed([b.path])).map(\.kind) == [.toolStarted("Read")])
        #expect(try box.total(.claude) == 1 + 1 + 10 + 100)
    }

    @Test func changedPathAndFullScanShareOffsetsWhateverThePathForm() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let a = transcript(box, "a")
        try box.write([assistantLine("a1", tool: "Bash")], to: a)
        let service = IngestionService(paths: box.paths, store: box.store)
        #expect(try service.ingestAll().count == 1)

        // The temporary directory is under a symlink (/var → /private/var): both spellings are the same file.
        try box.append([assistantLine("a2", tool: "Edit")], to: a)
        #expect(try service.ingest(.changed([a.path, SourceChangeFilter.realPath(a.path)])).count == 1)
        #expect(try service.ingestAll().isEmpty)
    }

    @Test func everyScopeReadsTheHookLog() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        try box.write([hookLine("UserPromptSubmit")], to: box.paths.hookEvents)
        let service = IngestionService(paths: box.paths, store: box.store)
        #expect(try service.ingest(.changed([])).map(\.kind) == [.promptSubmitted])
    }

    @Test func deletedOrUnrelatedChangedPathsAreSkipped() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let other = box.root.appendingPathComponent("elsewhere/x.jsonl")
        try box.write([assistantLine("x", tool: "Bash")], to: other)
        let service = IngestionService(paths: box.paths, store: box.store)
        #expect(try service.ingest(.changed([transcript(box, "gone").path, other.path, box.paths.database.path])).isEmpty)
        #expect(service.lastErrors.isEmpty)
        #expect(try box.total(.claude) == 0)
    }

    @Test func offsetsAreKeptInMemoryAfterTheFirstRead() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let a = transcript(box, "a")
        try box.write([assistantLine("a1", tool: "Bash")], to: a)
        let service = IngestionService(paths: box.paths, store: box.store)
        _ = try service.ingestAll()
        let key = try #require(try box.store.allOffsets().keys.first { $0.hasSuffix("/a.jsonl") })
        #expect(try box.store.offset(for: key) > 0)   // written through

        // Changed behind the service's back: the service keeps using its own copy.
        try box.store.setOffset(0, for: key)
        try box.append([assistantLine("a2")], to: a)
        #expect(try service.ingestAll().isEmpty)
        #expect(try box.store.offset(for: key) == SourceFileScanner.size(of: a))
    }

    @Test func lastChangesTellTheEarliestStoredUsageAndNewLimits() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        try box.write(try fixtureLines("claude-transcript"), to: box.claudeTranscript)
        try box.write(try fixtureLines("codex-rollout"), to: box.codexRollout)
        let service = IngestionService(paths: box.paths, store: box.store)

        _ = try service.ingestAll()
        #expect(service.lastChanges.earliestUsage == TimestampParser.parse("2026-12-08T07:41:47.465Z"))
        #expect(service.lastChanges.hasNewLimits)

        _ = try service.ingestAll()
        #expect(service.lastChanges == .none)
    }

    @Test func subagentTranscriptsGiveUsageButNoEvents() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let subagent = box.paths.claudeProjects.appendingPathComponent("-Users-mock-dev-p/s1/subagents/agent-a1.jsonl")
        try box.write([assistantLine("sub1", output: 5, tool: "Read")], to: subagent)
        try box.write([assistantLine("side1", output: 7, tool: "Grep", sidechain: true)], to: transcript(box, "s1"))

        let service = IngestionService(paths: box.paths, store: box.store)
        #expect(try service.ingestAll().isEmpty)
        #expect(try box.total(.claude) == 12)
    }

    @Test func linesAppendedJustBeforeRotationAreDrainedFromTheRotatedFile() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("hook-events")
        try box.write(Array(lines.prefix(2)), to: box.paths.hookEvents)
        let service = IngestionService(paths: box.paths, store: box.store, hookLogRotationBytes: 100)
        service.willRotateHookLog = { try box.append([lines[4]], to: box.paths.hookEvents) }

        let events = try service.ingestAll()

        #expect(events.map(\.kind) == [.promptSubmitted, .toolStarted("Bash"), .stopped])
        #expect(!FileManager.default.fileExists(atPath: box.paths.hookEvents.path))
        #expect(try box.store.offset(for: box.paths.hookEvents.path) == 0)
    }

    @Test func rotationWaitsForAWriterThatAlreadyOpenedTheLog() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("hook-events")
        try box.write(Array(lines.prefix(2)), to: box.paths.hookEvents)
        let service = IngestionService(paths: box.paths, store: box.store, hookLogRotationBytes: 100)

        try HookLogLock.withLock(for: box.paths.hookEvents, operation: LOCK_SH) {
            let writer = try FileHandle(forWritingTo: box.paths.hookEvents)
            defer { try? writer.close() }
            try writer.seekToEnd()

            #expect(try service.ingestAll().count == 2)
            #expect(!FileManager.default.fileExists(atPath: box.paths.rotatedHookEvents.path))
            try writer.write(contentsOf: Data((lines[4] + "\n").utf8))
        }

        #expect(try service.ingestAll().map(\.kind) == [.stopped])
        #expect(FileManager.default.fileExists(atPath: box.paths.rotatedHookEvents.path))
        #expect(try service.ingestAll().isEmpty)
    }

    @Test func lastHookTimesAreRecoveredAfterRestartAndIncludeNonSessionEvents() async throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let now = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))
        let older = now.addingTimeInterval(-15)
        try HookEventRecorder.record(provider: .codex, event: "Stop", stdin: Data(), paths: box.paths, now: now)
        try HookEventRecorder.record(event: "Stop", stdin: Data(), paths: box.paths, now: older)
        try HookEventRecorder.record(provider: .codex, event: "Stop", stdin: Data(), paths: box.paths, now: older)
        let engine = try DashboardEngine.open(paths: box.paths)
        await engine.ingest(now: now)
        #expect(await engine.latestHookEvents == [.codex: now, .claude: older])

        let restarted = try DashboardEngine.open(paths: box.paths)
        await restarted.ingest(now: now)
        #expect(await restarted.latestHookEvents == [.codex: now, .claude: older])
    }

    @Test func failedHookLogReadNeverRotates() throws {
        let box = try IngestionSandbox()
        defer { box.cleanUp() }
        let lines = try fixtureLines("hook-events")
        try box.write(Array(lines.prefix(2)), to: box.paths.hookEvents)
        _ = try IngestionService(paths: box.paths, store: box.store).ingestAll()   // consumed > 100 bytes, not rotated

        try box.append([lines[4]], to: box.paths.hookEvents)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: box.paths.hookEvents.path)
        let service = IngestionService(paths: box.paths, store: box.store, hookLogRotationBytes: 100)
        _ = try? service.ingestAll()

        #expect(service.lastErrors.count == 1)
        #expect(FileManager.default.fileExists(atPath: box.paths.hookEvents.path))
        #expect(!FileManager.default.fileExists(atPath: box.paths.rotatedHookEvents.path))
    }

    @Test func scopesMerge() {
        #expect(IngestionScope.changed(["a"]).merged(with: .changed(["b"])) == .changed(["a", "b"]))
        #expect(IngestionScope.changed(["a"]).merged(with: .all) == .all)
        #expect(IngestionScope.all.merged(with: .changed(["b"])) == .all)
    }
}
