import Foundation
import Testing
@testable import DashboardCore

/// Real recorded relay lines (anonymised, live test of 2026-12-10: Codex 0.174, Antigravity 2.39 / agy 1.5.26)
/// through `HookEventParser` and `SessionStateMachine`.
struct LiveReplayTests {
    private static let codexSession = "00000000-0000-4000-8000-000000000045"
    private static let askingConversation = "00000000-0000-4000-8000-000000000058"
    private static let idleConversation = "00000000-0000-4000-8000-000000000001"

    private func lines(_ name: String, in subdirectory: String) throws -> [String] {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "jsonl", subdirectory: subdirectory))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    private func codexLines() throws -> [String] { try lines("hook-lines-0.174", in: "Fixtures/codex") }
    private func antigravityLines() throws -> [String] { try lines("hook-lines-2.39", in: "Fixtures/antigravity") }

    private func events(_ lines: [String]) throws -> [SessionEvent] {
        try lines.map { try #require(HookEventParser.parse(line: $0), "\($0)") }
    }

    /// The snapshot of `sessionId` after `events`, read right after the last one.
    private func snapshot(of sessionId: String, after events: [SessionEvent]) throws -> SessionSnapshot {
        var machine = SessionStateMachine()
        for event in events { machine.apply(event) }
        let now = try #require(events.last).timestamp.addingTimeInterval(1)
        return try #require(machine.snapshots(at: now).first { $0.sessionId == sessionId })
    }

    private func state(of sessionId: String, after events: [SessionEvent]) throws -> SessionState {
        try snapshot(of: sessionId, after: events).state
    }

    /// The events up to and including the first one of `sessionId` matching `isMatch`.
    private func prefix(
        _ events: [SessionEvent], through sessionId: String, where isMatch: (SessionEvent) -> Bool
    ) throws -> [SessionEvent] {
        let index = try #require(events.firstIndex { $0.sessionId == sessionId && isMatch($0) })
        return Array(events[...index])
    }

    @Test func everyRealLineParses() throws {
        #expect(try events(codexLines()).count == 19)
        #expect(try events(antigravityLines()).count == 83)
    }

    // MARK: Codex

    /// L1: Codex 0.174 sends no `PermissionRequest` while it waits for an approval: `PreToolUse` of the
    /// `request_permissions` tool is the wait, its `PostToolUse` (37 s later) the answer.
    @Test func codexRequestPermissionsToolIsAPermissionWait() throws {
        let all = try events(codexLines())
        let asked = try prefix(all, through: Self.codexSession) { $0.kind == .notification(.permission) }
        let askedAt = try #require(asked.last).timestamp
        #expect(try state(of: Self.codexSession, after: asked) == .waiting(.permission, since: askedAt))

        let answered = Array(all.prefix(asked.count + 1))
        let answeredAt = try #require(answered.last).timestamp
        #expect(answeredAt.timeIntervalSince(askedAt) > 37)
        #expect(try state(of: Self.codexSession, after: answered) == .working(since: answeredAt))

        // M2: the detail names the tool the session waits on, not the previous turn's; the answer keeps it.
        #expect(try snapshot(of: Self.codexSession, after: asked).lastAction == "request_permissions")
        #expect(try snapshot(of: Self.codexSession, after: answered).lastAction == "request_permissions")

        // The turn then ends: a ready answer.
        let stop = try #require(all.last { $0.sessionId == Self.codexSession && $0.kind == .stopped })
        #expect(try state(of: Self.codexSession, after: all) == .ready(since: stop.timestamp))
    }

    // MARK: Antigravity

    @Test func askQuestionWaitsThenWorks() throws {
        let all = try events(antigravityLines())
        let asked = try prefix(all, through: Self.askingConversation) { $0.kind == .notification(.question) }
        let askedAt = try #require(asked.last).timestamp
        #expect(try state(of: Self.askingConversation, after: asked) == .waiting(.question, since: askedAt))

        let answered = try prefix(all, through: Self.askingConversation) {
            $0.kind == .promptSubmitted && $0.timestamp > askedAt
        }
        let answeredAt = try #require(answered.last).timestamp
        #expect(try state(of: Self.askingConversation, after: answered) == .working(since: answeredAt))
    }

    /// `Stop` with `fullyIdle: true` (and `terminationReason: NO_TOOL_CALL`): a ready answer.
    @Test func fullyIdleStopIsReady() throws {
        let all = try events(antigravityLines())
        let stop = try #require(all.last { $0.sessionId == Self.idleConversation })
        #expect(stop.kind == .stopped)
        let own = all.filter { $0.sessionId == Self.idleConversation }
        #expect(try state(of: Self.idleConversation, after: own) == .ready(since: stop.timestamp))
    }

    /// `Stop` with `fullyIdle: false` (subagents still running): still working.
    @Test func notFullyIdleStopStaysWorking() throws {
        let all = try events(antigravityLines())
        let own = all.filter { $0.sessionId == Self.askingConversation }
        #expect(try #require(own.last).kind == .heartbeat)
        #expect(try state(of: Self.askingConversation, after: own).isWorking)
    }
}
