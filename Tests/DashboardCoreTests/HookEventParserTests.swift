import Foundation
import Testing
@testable import DashboardCore

struct HookEventParserTests {
    private func lines() throws -> [String] {
        let url = try #require(Bundle.module.url(forResource: "hook-events", withExtension: "jsonl", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    @Test func mapsAllHookEvents() throws {
        let events = try lines().prefix(7).map { try #require(HookEventParser.parse(line: $0)) }
        #expect(events.map(\.kind) == [
            .promptSubmitted,
            .toolStarted("Bash"),
            .notification(.permission),
            .notification(.question),
            .stopped,
            .started,
            .ended,
        ])
        #expect(events.allSatisfy { $0.provider == .claude })
    }

    @Test func notificationPermissionVsQuestion() throws {
        let l = try lines()
        #expect(HookEventParser.parse(line: l[2])?.kind == .notification(.permission))
        #expect(HookEventParser.parse(line: l[3])?.kind == .notification(.question))
        let noMessage = #"{"ts":1,"event":"Notification","payload":{"session_id":"s","cwd":"/a/b"}}"#
        #expect(HookEventParser.parse(line: noMessage)?.kind == .notification(.question))
    }

    @Test func notificationTypeMarksAPermissionRequest() {
        let line = #"{"ts":1,"event":"Notification","payload":{"session_id":"s","notification_type":"permission_prompt","message":"Claude needs your attention"}}"#
        #expect(HookEventParser.parse(line: line)?.kind == .notification(.permission))
        let idle = #"{"ts":1,"event":"Notification","payload":{"session_id":"s","notification_type":"idle_prompt","message":"Claude is waiting for your input"}}"#
        #expect(HookEventParser.parse(line: idle)?.kind == .notification(.question))
    }

    @Test func nonEmptyAgentIdMarksASubagentEvent() {
        let subagent = #"{"ts":1,"event":"PreToolUse","payload":{"session_id":"s","agent_id":"a1","tool_name":"Read"}}"#
        let empty = #"{"ts":1,"event":"PreToolUse","payload":{"session_id":"s","agent_id":"","tool_name":"Read"}}"#
        let main = #"{"ts":1,"event":"PreToolUse","payload":{"session_id":"s","tool_name":"Read"}}"#
        #expect(HookEventParser.parse(line: subagent)?.isFromSubagent == true)
        #expect(HookEventParser.parse(line: empty)?.isFromSubagent == false)
        #expect(HookEventParser.parse(line: main)?.isFromSubagent == false)
    }

    @Test func readsSessionProjectAndTimestamp() throws {
        let first = try #require(HookEventParser.parse(line: try lines()[0]))
        #expect(first.sessionId == "11111111-aaaa-4bbb-8ccc-000000000001")
        #expect(first.project == "chat.anomaleet.com")
        #expect(first.timestamp == Date(timeIntervalSince1970: 1_796_715_701.5))
        let start = try #require(HookEventParser.parse(line: try lines()[5]))
        #expect(start.project == "xeneon-ai-dashboard")
        #expect(start.timestamp == Date(timeIntervalSince1970: 1_796_715_600))
    }

    @Test func ignoresUnknownMalformedAndNonObjectPayloads() throws {
        let l = try lines()
        #expect(HookEventParser.parse(line: l[7]) == nil)   // PostToolUse: not tracked
        #expect(HookEventParser.parse(line: l[8]) == nil)   // payload stored as plain string
        #expect(HookEventParser.parse(line: l[9]) == nil)   // truncated line
        #expect(HookEventParser.parse(line: "") == nil)
        #expect(HookEventParser.parse(line: #"{"ts":1,"event":"Stop","payload":{"cwd":"/a"}}"#) == nil) // no session id
    }

    @Test func missingCwdYieldsEmptyProject() throws {
        let event = try #require(HookEventParser.parse(line: #"{"ts":1,"event":"Stop","payload":{"session_id":"s"}}"#))
        #expect(event.project == "")
    }
}
