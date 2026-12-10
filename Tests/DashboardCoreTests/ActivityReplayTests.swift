import Foundation
import Testing
@testable import DashboardCore

/// A Claude relay line of `hook-events.jsonl`, shaped like the real ones (`Fixtures/hook-events.jsonl`).
func activityHookLine(_ event: String, session: String, at date: Date, extra: String = "") -> String {
    #"{"ts":\#(date.timeIntervalSince1970),"event":"\#(event)","payload":{"session_id":"\#(session)","cwd":"/Users/example/dev/\#(session)","hook_event_name":"\#(event)"\#(extra)}}"#
}

/// The fixture's newest line is its `SessionEnd`, at 1796719200.
private let fixtureNow = Date(timeIntervalSince1970: 1_796_719_300)
private let s1 = "claude:11111111-aaaa-4bbb-8ccc-000000000001"
private let s2 = "claude:22222222-aaaa-4bbb-8ccc-000000000002"

private func write(_ lines: [String], to url: URL) throws {
    try Data(lines.map { $0 + "\n" }.joined().utf8).write(to: url)
}

@Suite struct ActivityReplayTests {
    @Test func replayProducesTransitionsWithRealTimes() throws {
        let dir = try ShortTempDirectory()
        let log = dir.url.appendingPathComponent(AppConstants.hookEventsFileName)
        try write(try fixtureLines("hook-events"), to: log)

        let events = ActivityReplay.events(hookLog: log, rotated: nil, now: fixtureNow)

        let expected: [(String, ActivityKind, TimeInterval)] = [
            (s2, .ended, 1_796_719_200),
            (s1, .startedWorking, 1_796_715_706),   // PostToolUse after the answer: working again, same tool
            (s1, .answerReady, 1_796_715_705),
            (s1, .needsApproval(.permission, tool: "Bash"), 1_796_715_703),   // the "waiting for your input" reminder adds nothing
            (s1, .toolChanged("Bash"), 1_796_715_702.25),
            (s1, .startedWorking, 1_796_715_701.5),
            (s2, .idle, 1_796_715_600),
        ]
        #expect(events.map(\.sessionKey) == expected.map(\.0))
        #expect(events.map(\.kind) == expected.map(\.1))
        #expect(events.map(\.at) == expected.map { Date(timeIntervalSince1970: $0.2) })
        #expect(events.allSatisfy { $0.source == .hooks })
        #expect(events.first { $0.sessionKey == s1 }?.project == "chat.anomaleet.com")
    }

    /// Review Focus 4: a 1 MB log with garbage in the middle. Only the last `maxBytes` are read, from a line boundary:
    /// the read starts right after the junk prefix of a line, where a valid line begins that must not be replayed
    /// (it is the cut end of a line), and the head is never reached.
    @Test func replayReadsTailOnlyAndSkipsBadLines() throws {
        let dir = try ShortTempDirectory()
        let log = dir.url.appendingPathComponent(AppConstants.hookEventsFileName)
        let maxBytes = AppConstants.activityReplayBytes
        let base = fixtureNow.addingTimeInterval(-3600)
        let alternating = { (index: Int) in index.isMultiple(of: 2) ? "UserPromptSubmit" : "Stop" }

        let head = (0..<2_000).map { activityHookLine(alternating($0), session: "head", at: base + Double($0) * 0.01) }
        let ghost = activityHookLine("UserPromptSubmit", session: "ghost", at: base + 50)
        let straddling = String(repeating: "#", count: 300_000) + ghost
        let valid = (0..<100).map { activityHookLine(alternating($0), session: "tail", at: base + 100 + Double($0)) }
        var garbage = ["not json at all", #"{"ts":"#, String(repeating: "\u{1}\u{2}", count: 40), #"{"ts":1,"event":"Stop"}"#,
                       #"{"ts":1796719000,"event":"Stop","payload":"not json from stdin"}"#]
        // A padding line sizes the tail so that the last `maxBytes` start exactly where the ghost line starts.
        let fixedBytes = Data((valid + garbage).map { $0 + "\n" }.joined().utf8).count + ghost.utf8.count + 1
        garbage.append(String(repeating: "x", count: maxBytes - fixedBytes - 1))
        let tail = Array(valid[..<50]) + garbage + Array(valid[50...])
        try write(head + [straddling] + tail, to: log)
        let size = try #require(try FileManager.default.attributesOfItem(atPath: log.path)[.size] as? Int)
        #expect(size > 1_000_000)
        #expect(Data((tail.map { $0 + "\n" }.joined() + ghost + "\n").utf8).count == maxBytes)

        let events = ActivityReplay.events(hookLog: log, rotated: nil, now: fixtureNow, maxBytes: maxBytes)

        #expect(Set(events.map(\.sessionKey)) == ["claude:tail"])
        #expect(events.count == valid.count)   // below the log's capacity, so nothing is hidden by it
        #expect(events.allSatisfy { $0.kind == .startedWorking || $0.kind == .answerReady })
        #expect(events.first?.at == base + 100 + Double(valid.count - 1))
    }

    @Test func replayFallsBackToRotatedTail() throws {
        let dir = try ShortTempDirectory()
        let log = dir.url.appendingPathComponent(AppConstants.hookEventsFileName)
        let rotated = URL(fileURLWithPath: log.path + AppConstants.rotatedLogSuffix)
        let base = fixtureNow.addingTimeInterval(-600)
        try write([activityHookLine("UserPromptSubmit", session: "s", at: base)], to: rotated)
        try write([activityHookLine("Stop", session: "s", at: base + 10)], to: log)

        let events = ActivityReplay.events(hookLog: log, rotated: rotated, now: fixtureNow)

        #expect(events.map(\.kind) == [.answerReady, .startedWorking])
        // With the hook log gone (rotated, not yet recreated), the rotated tail alone.
        try FileManager.default.removeItem(at: log)
        #expect(ActivityReplay.events(hookLog: log, rotated: rotated, now: fixtureNow).map(\.kind) == [.startedWorking])
    }

    @Test func replayMissingFileIsEmpty() throws {
        let dir = try ShortTempDirectory()
        let log = dir.url.appendingPathComponent(AppConstants.hookEventsFileName)
        let rotated = URL(fileURLWithPath: log.path + AppConstants.rotatedLogSuffix)
        #expect(ActivityReplay.events(hookLog: log, rotated: rotated, now: fixtureNow).isEmpty)
        #expect(ActivityReplay.events(hookLog: dir.url, rotated: nil, now: fixtureNow).isEmpty)   // a directory
    }

    @Test func replayReportsUnreadableLog() throws {
        let dir = try ShortTempDirectory()
        let log = dir.url.appendingPathComponent(AppConstants.hookEventsFileName)
        let rotated = URL(fileURLWithPath: log.path + AppConstants.rotatedLogSuffix)
        #expect(!ActivityReplay.replay(hookLog: log, rotated: rotated, now: fixtureNow).isHookLogUnreadable)   // missing

        try write([activityHookLine("UserPromptSubmit", session: "s", at: fixtureNow - 60)], to: log)
        #expect(!ActivityReplay.replay(hookLog: log, rotated: rotated, now: fixtureNow).isHookLogUnreadable)

        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: log.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: log.path) }
        let outcome = ActivityReplay.replay(hookLog: log, rotated: rotated, now: fixtureNow)
        #expect(outcome.isHookLogUnreadable)
        #expect(outcome.events.isEmpty)
        #expect(ActivityReplay.replay(hookLog: dir.url, rotated: nil, now: fixtureNow).isHookLogUnreadable)   // a directory
    }

    @Test func replayHonours24hWindow() throws {
        let dir = try ShortTempDirectory()
        let log = dir.url.appendingPathComponent(AppConstants.hookEventsFileName)
        let outside = fixtureNow.addingTimeInterval(-AppConstants.recentSessionWindow - 60)
        try write([
            activityHookLine("UserPromptSubmit", session: "old", at: outside),
            activityHookLine("UserPromptSubmit", session: "new", at: fixtureNow.addingTimeInterval(-60)),
        ], to: log)

        let events = ActivityReplay.events(hookLog: log, rotated: nil, now: fixtureNow)

        #expect(events.map(\.sessionKey) == ["claude:new"])
    }
}
