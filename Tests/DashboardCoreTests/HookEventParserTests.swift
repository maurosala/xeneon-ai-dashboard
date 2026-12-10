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

    // MARK: Codex

    private func codexLines() throws -> [String] {
        let url = try #require(Bundle.module.url(forResource: "hook-events", withExtension: "jsonl", subdirectory: "Fixtures/codex"))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    @Test func codexMappingTable() throws {
        let events = try codexLines().map { try #require(HookEventParser.parse(line: $0)) }
        #expect(events.map(\.kind) == [
            .started, .promptSubmitted, .toolStarted("Bash"), .notification(.permission), .toolStarted("Bash"),
            .heartbeat, .heartbeat, .interrupted, .stopped, .ended,
        ])
        #expect(events.map(\.isFromSubagent) == [false, false, false, false, false, true, true, false, false, false])
        #expect(events.allSatisfy { $0.provider == .codex && $0.project == "mock-project" })
        #expect(events.allSatisfy { $0.sessionId == "00000000-0000-4000-8000-000000000001" })
    }

    /// L1: the `request_permissions` tool is Codex's approval wait; its `PostToolUse` resumes work and names no action.
    /// `PermissionRequest` keeps its own mapping.
    @Test func codexRequestPermissionsToolIsAPermissionWait() {
        func kind(_ event: String, tool: String) -> SessionEvent.Kind? {
            HookEventParser.parse(line: #"{"ts":1,"event":"\#(event)","provider":"codex","payload":{"session_id":"s","tool_name":"\#(tool)"}}"#)?.kind
        }
        #expect(kind("PreToolUse", tool: "request_permissions") == .notification(.permission))
        #expect(kind("PostToolUse", tool: "request_permissions") == .promptSubmitted)
        #expect(kind("PreToolUse", tool: "Bash") == .toolStarted("Bash"))
        #expect(kind("PostToolUse", tool: "Bash") == .toolStarted("Bash"))
        #expect(kind("PermissionRequest", tool: "Bash") == .notification(.permission))
        // M2: the wait names its tool as the session's last action; other kinds name none beyond their tool.
        let wait = #"{"ts":1,"event":"PreToolUse","provider":"codex","payload":{"session_id":"s","tool_name":"request_permissions"}}"#
        #expect(HookEventParser.parse(line: wait)?.action == "request_permissions")
        let request = #"{"ts":1,"event":"PermissionRequest","provider":"codex","payload":{"session_id":"s","tool_name":"Bash"}}"#
        #expect(HookEventParser.parse(line: request)?.action == nil)
        // Claude has no such tool: a tool of that name is just a tool.
        let claude = #"{"ts":1,"event":"PreToolUse","payload":{"session_id":"s","tool_name":"request_permissions"}}"#
        #expect(HookEventParser.parse(line: claude)?.kind == .toolStarted("request_permissions"))
    }

    @Test func everyCodexHookEventMapsToSomething() throws {
        for event in CodexHookEvent.allCases {
            let line = #"{"ts":1,"event":"\#(event.rawValue)","provider":"codex","payload":{"session_id":"s"}}"#
            #expect(HookEventParser.parse(line: line) != nil, "\(event)")
        }
    }

    @Test func unknownCodexEventsAreIgnored() {
        #expect(HookEventParser.parse(line: #"{"ts":1,"event":"Notification","provider":"codex","payload":{"session_id":"s"}}"#) == nil)
        #expect(HookEventParser.parse(line: #"{"ts":1,"event":"Stop","provider":"gemini","payload":{"session_id":"s"}}"#) == nil)
    }

    @Test func linesWithoutProviderStayClaude() throws {
        let line = #"{"ts":1,"event":"Stop","payload":{"session_id":"s"}}"#
        #expect(HookEventParser.parse(line: line)?.provider == .claude)
        // A Codex-only event name is not a Claude event.
        #expect(HookEventParser.parse(line: #"{"ts":1,"event":"PermissionRequest","payload":{"session_id":"s"}}"#) == nil)
    }

    /// `reason` is dropped too (Ruling R6): on a `PermissionRequest` it may quote commands or paths.
    @Test func codexPayloadNeverKeepsPromptToolInputOrReason() throws {
        let stdin: [String: Any] = [
            "session_id": "s", "cwd": "/a/p", "hook_event_name": "UserPromptSubmit", "turn_id": "t", "model": "m",
            "prompt": "my private prompt", "tool_input": ["command": "echo secret"], "tool_response": "out",
            "last_assistant_message": "answer", "transcript_path": "/x.jsonl", "source": "startup", "reason": "why: rm /secret",
            "agent_type": "worker",
        ]
        let data = try HookEventRecorder.line(
            provider: .codex, event: "UserPromptSubmit", stdin: JSONSerialization.data(withJSONObject: stdin), now: Date(timeIntervalSince1970: 5))
        let raw = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(raw["provider"] as? String == "codex")
        let payload = try #require(raw["payload"] as? [String: Any])
        #expect(Set(payload.keys) == ["session_id", "cwd", "hook_event_name", "turn_id", "source", "agent_type"])
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("secret") && !text.contains("private prompt") && !text.contains("answer"))
    }

    @Test func claudeLinesKeepTheirShapeWithoutProviderKey() throws {
        let data = try HookEventRecorder.line(event: "Stop", stdin: Data(#"{"session_id":"s"}"#.utf8), now: Date(timeIntervalSince1970: 5))
        let raw = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(raw.keys) == ["ts", "event", "payload"])
    }
}
