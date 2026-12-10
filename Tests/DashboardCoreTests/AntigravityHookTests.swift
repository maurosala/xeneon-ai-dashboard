import Foundation
import Testing
@testable import DashboardCore

/// Antigravity hook relay: invocation, response bodies, privacy filter, surface and the event mapping into the state
/// machine.
///
/// - Mapping and state run on real recorded lines (`hook-lines-2.39.jsonl`: Antigravity 2.39, agy 1.5.26, live test of
///   2026-12-10, anonymised), re-timed and re-addressed to one conversation where a test needs a sequence. Real
///   conversations send `cwd: ""` and `workspacePaths: []`, so their project is empty.
/// - The relay's input (stdin, before the privacy filter) is never recorded, so the filter's tests use `hook-stdin/`:
///   the real payload shape plus the fields the relay drops (`transcriptPath`, `lastUserInput`, `toolCall.args`, …),
///   from the docs. The cancelled and failed stops have no real sample yet: `stop-canceled`, `stop-error` are
///   doc-derived too.
struct AntigravityHookTests {
    private let t0 = Date(timeIntervalSince1970: 1_797_000_000)
    private let conversationId = "00000000-0000-4000-8000-000000000001"
    private static let allow = "{\"decision\":\"allow\"}\n"
    private static let empty = "{}\n"

    // MARK: Helpers

    private static func realLines() throws -> [String] {
        let url = try #require(Bundle.module.url(
            forResource: "hook-lines-2.39", withExtension: "jsonl", subdirectory: "Fixtures/antigravity"))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    /// The first real line of `event` (with that tool, or that `fullyIdle`), re-timed to `t0 + offset` and re-addressed
    /// to `conversationId`; every other field as recorded.
    private func real(
        _ event: String, tool: String? = nil, fullyIdle: Bool? = nil, at offset: TimeInterval = 0
    ) throws -> String {
        let objects = try Self.realLines().map { try #require(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any]) }
        var object = try #require(objects.first { object in
            let payload = object["payload"] as? [String: Any]
            return object["event"] as? String == event
                && (tool == nil || (payload?["toolCall"] as? [String: Any])?["name"] as? String == tool)
                && (fullyIdle == nil || payload?["fullyIdle"] as? Bool == fullyIdle)
        }, "\(event) \(tool ?? "") \(String(describing: fullyIdle))")
        var payload = try #require(object["payload"] as? [String: Any])
        payload["conversationId"] = conversationId
        object["payload"] = payload
        object["ts"] = t0.addingTimeInterval(offset).timeIntervalSince1970
        return String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    private func stdin(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(
            forResource: name, withExtension: "json", subdirectory: "Fixtures/antigravity/hook-stdin"))
        return try Data(contentsOf: url)
    }

    private func object(_ name: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: stdin(name)) as? [String: Any])
    }

    /// The line the relay would record for this stdin.
    private func line(_ event: String, _ data: Data, at offset: TimeInterval = 0) throws -> String {
        let line = try HookEventRecorder.line(provider: .antigravity, event: event, stdin: data, now: t0.addingTimeInterval(offset))
        return String(decoding: line, as: UTF8.self)
    }

    private func line(_ event: String, fixture: String, at offset: TimeInterval = 0) throws -> String {
        try line(event, stdin(fixture), at: offset)
    }

    private func recordedPayload(_ stdin: [String: Any], event: String = "PreToolUse") throws -> (payload: [String: Any], text: String) {
        let text = try line(event, JSONSerialization.data(withJSONObject: stdin))
        let raw = try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        return (try #require(raw["payload"] as? [String: Any]), text)
    }

    private func machine(_ lines: [String]) throws -> SessionStateMachine {
        var machine = SessionStateMachine()
        for line in lines { machine.apply(try #require(HookEventParser.parse(line: line))) }
        return machine
    }

    private func state(_ lines: [String]) throws -> SessionState? {
        try machine(lines).snapshots(at: t0.addingTimeInterval(10)).first?.state
    }


    // MARK: Invocation and responses

    @Test func invocationParsing() {
        let invocation = HookInvocation.parse(["hook", "antigravity", "PreToolUse"])
        #expect(invocation == HookInvocation(provider: .antigravity, event: "PreToolUse"))
        #expect(HookInvocation.parse(["hook", "antigravity"]) == nil)

        for event in AntigravityHookEvent.allCases {
            let body = String(decoding: HookInvocation(provider: .antigravity, event: event.rawValue).responseBody, as: UTF8.self)
            #expect(body == (event == .preToolUse ? Self.allow : Self.empty), "\(event)")
        }
        #expect(AntigravityHookEvent.allCases.map(\.rawValue)
            == ["SessionStart", "PreInvocation", "PostInvocation", "PreToolUse", "PostToolUse", "Stop"])
        #expect(String(decoding: HookInvocation(provider: .antigravity, event: "Bogus").responseBody, as: UTF8.self) == Self.empty)
        // Without an event name the relay still answers Antigravity with an empty object.
        #expect(String(decoding: HookInvocation.fallbackResponseBody(for: ["hook", "antigravity"]), as: UTF8.self) == Self.empty)
        #expect(HookInvocation.fallbackResponseBody(for: ["hook", "codex"]).isEmpty)
        // Codex and Claude are unchanged.
        #expect(HookInvocation(provider: .codex, event: "PreToolUse").responseBody.isEmpty)
        #expect(HookInvocation(provider: .claude, event: "PreToolUse").responseBody.isEmpty)
    }

    // MARK: Mapping

    @Test func antigravityMappingTable() throws {
        let table: [(line: String, kind: SessionEvent.Kind)] = [
            (try real("SessionStart"), .started),
            (try real("PreInvocation"), .promptSubmitted),
            (try real("PostInvocation"), .heartbeat),
            (try real("PreToolUse", tool: "run_command"), .toolStarted("run_command")),
            (try real("PreToolUse", tool: "ask_question"), .notification(.question)),
            (try real("PostToolUse", tool: "ask_question"), .promptSubmitted),
            (try real("PostToolUse", tool: "read_file"), .toolStarted("read_file")),
            (try real("PreToolUse", tool: "invoke_subagent"), .toolStarted("invoke_subagent")),
            (try real("Stop", fullyIdle: true), .stopped),
            (try real("Stop", fullyIdle: false), .heartbeat),
            (try line("Stop", fixture: "stop-canceled"), .interrupted),
            (try line("Stop", fixture: "stop-error"), .failed),
        ]
        for row in table {
            let event = try #require(HookEventParser.parse(line: row.line), "\(row.line)")
            #expect(event.kind == row.kind, "\(row.line)")
            #expect(event.provider == .antigravity)
            #expect(event.sessionId == conversationId)
            // Real conversations send `cwd: ""` and `workspacePaths: []`: no project (the title falls back).
            #expect(event.project == "")
            #expect(!event.isFromSubagent)
        }
    }

    /// Spec §7.5: approvals stay undetected; only `ask_question` makes a (question) wait. Every real line, read under
    /// every event name.
    @Test func noEventMakesAPermissionWait() throws {
        for line in try Self.realLines() {
            var object = try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            let tool = ((object["payload"] as? [String: Any])?["toolCall"] as? [String: Any])?["name"] as? String
            for event in AntigravityHookEvent.allCases {
                object["event"] = event.rawValue
                let renamed = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
                if case .notification(let reason) = HookEventParser.parse(line: renamed)?.kind {
                    #expect(reason == .question && event == .preToolUse && tool == "ask_question", "\(line) \(event)")
                }
            }
        }
    }

    @Test func missingConversationIdOrUnknownEventIsIgnored() throws {
        var object = try object("pre-tool-use")
        object["conversationId"] = nil
        #expect(HookEventParser.parse(line: try line("PreToolUse", JSONSerialization.data(withJSONObject: object))) == nil)
        object["conversationId"] = ""
        #expect(HookEventParser.parse(line: try line("PreToolUse", JSONSerialization.data(withJSONObject: object))) == nil)
        #expect(HookEventParser.parse(line: try line("Notification", fixture: "pre-tool-use")) == nil)
        #expect(HookEventParser.parse(line: try real("SessionStart").replacingOccurrences(of: "SessionStart", with: "SessionEnd")) == nil)
    }

    @Test func projectFallsBackToTheFirstWorkspacePath() throws {
        var object = try object("pre-tool-use")
        object["cwd"] = nil
        object["workspacePaths"] = ["/Users/example/dev/first-root", "/Users/example/dev/second-root"]
        let event = try #require(HookEventParser.parse(line: try line("PreToolUse", JSONSerialization.data(withJSONObject: object))))
        #expect(event.project == "first-root")
        object["cwd"] = "/Users/example/dev/cwd-root"
        let withCwd = try #require(HookEventParser.parse(line: try line("PreToolUse", JSONSerialization.data(withJSONObject: object))))
        #expect(withCwd.project == "cwd-root")
        object["cwd"] = nil
        object["workspacePaths"] = nil
        let bare = try #require(HookEventParser.parse(line: try line("PreToolUse", JSONSerialization.data(withJSONObject: object))))
        #expect(bare.project == "")
    }

    // MARK: Privacy

    @Test func payloadNeverKeepsPromptArgsOrPaths() throws {
        let (payload, text) = try recordedPayload(try object("pre-tool-use"))
        #expect(Set(payload.keys) == [
            "conversationId", "hookEventName", "cwd", "workspacePaths", "modelName", "stepIdx", "toolCall", "surface",
        ])
        let toolCall = try #require(payload["toolCall"] as? [String: Any])
        #expect(Set(toolCall.keys) == ["id", "name"])
        #expect(toolCall["name"] as? String == "run_command")
        #expect(payload["surface"] as? String == "app")
        for forbidden in ["lastUserInput", "args", "transcriptPath", "artifactDirectoryPath", "example prompt text",
                          "echo example", "/.gemini/", "transcript.jsonl"] {
            #expect(!text.contains(forbidden), "\(forbidden)")
        }

        let (stopPayload, stopText) = try recordedPayload(try object("stop-error"), event: "Stop")
        #expect(Set(stopPayload.keys) == [
            "conversationId", "hookEventName", "cwd", "workspacePaths", "modelName", "terminationReason", "fullyIdle",
            "continuationActive", "surface",
        ])
        #expect(stopPayload["fullyIdle"] as? Bool == true)
        #expect(!stopText.contains("executionNum"))

        let (postPayload, postText) = try recordedPayload(try object("post-tool-use"), event: "PostToolUse")
        #expect(postPayload["error"] == nil && !postText.contains("\"error\""))
    }

    /// Kept keys holding the wrong shape (an object, an array of objects) are dropped, so nothing nested can carry a
    /// prompt, tool arguments or a path to disk.
    @Test func keptKeysWithUnexpectedShapesAreDropped() throws {
        let stdin: [String: Any] = [
            "conversationId": "c1",
            "cwd": ["lastUserInput": "SECRET-1"],
            "workspacePaths": ["/Users/example/dev/a", ["args": "SECRET-2"], 7],
            "modelName": ["SECRET-3"],
            "hookEventName": "PreToolUse",
            "stepIdx": "SECRET-4",
            "invocationNum": 2,
            "fullyIdle": "SECRET-5",
            "continuationActive": 1,
            "terminationReason": ["error": "SECRET-6"],
            "toolCall": ["id": ["SECRET-7"], "name": "run_command", "args": ["command": "SECRET-8"], "extra": "SECRET-9"],
            "error": "SECRET-10",
            "transcriptPath": "/Users/example/.gemini/antigravity-cli/SECRET-11/t.jsonl",
            "SECRET-12": "unexpected key",
        ]
        let (payload, text) = try recordedPayload(stdin)
        #expect(!text.contains("SECRET"))
        #expect(Set(payload.keys) == ["conversationId", "workspacePaths", "hookEventName", "invocationNum", "toolCall", "surface"])
        #expect(payload["workspacePaths"] as? [String] == ["/Users/example/dev/a"])
        #expect(payload["toolCall"] as? [String: String] == ["name": "run_command"])
        #expect(payload["surface"] as? String == "cli")

        let noToolCall = try recordedPayload(["conversationId": "c1", "toolCall": ["args": ["x": "SECRET"]]]).payload
        #expect(noToolCall["toolCall"] == nil)
    }

    @Test func invalidOrOversizedStdinRecordsAnEmptyPayload() throws {
        for data in [Data("not json".utf8), Data("[1,2]".utf8), Data(repeating: 0x61, count: AppConstants.hookStdinLimit + 1)] {
            let raw = try #require(JSONSerialization.jsonObject(with: Data(try line("Stop", data).utf8)) as? [String: Any])
            #expect((raw["payload"] as? [String: Any])?.isEmpty == true)
            #expect(raw["provider"] as? String == "antigravity")
        }
    }

    @Test func surfaceFromTranscriptPath() throws {
        let cases: [(Any?, String)] = [
            ("/Users/example/.gemini/antigravity/brain/c1/transcript.jsonl", "app"),
            ("/Users/example/.gemini/antigravity-cli/conversations/c1/transcript.jsonl", "cli"),
            ("/Users/example/.gemini/antigravity-ide/brain/c1/transcript.jsonl", "ide"),
            (nil, "unknown"),
            (42, "unknown"),
            ("", "unknown"),
            ("/Users/example/elsewhere/antigravity/transcript.jsonl", "unknown"),
            ("/Users/example/.gemini/config/antigravity/transcript.jsonl", "unknown"),
            ("/Users/example/.gemini/antigravity-cli-old/transcript.jsonl", "unknown"),
            ("/Users/example/.gemini/antigravityx/transcript.jsonl", "unknown"),
            ("/Users/example/not.gemini/antigravity/transcript.jsonl", "unknown"),
        ]
        for (path, surface) in cases {
            var stdin: [String: Any] = ["conversationId": "c1"]
            stdin["transcriptPath"] = path
            #expect(AntigravityPayloadFilter.filtered(stdin)["surface"] as? String == surface, "\(String(describing: path))")
        }
        #expect(AntigravitySurface.allCases.map(\.rawValue) == ["app", "cli", "ide", "unknown"])
    }

    // MARK: State

    @Test func questionWaitsThenClears() throws {
        let waiting = [try real("PreInvocation"), try real("PreToolUse", tool: "ask_question", at: 1)]
        #expect(try state(waiting) == .waiting(.question, since: t0.addingTimeInterval(1)))
        let answered = waiting + [try real("PostToolUse", tool: "ask_question", at: 2)]
        #expect(try state(answered) == .working(since: t0.addingTimeInterval(2)))
    }

    /// Answering `ask_question` resumes work but is not an action: the last tool shown before the question stays.
    @Test func answeredQuestionKeepsThePreviousAction() throws {
        let lines = [
            try real("PreToolUse", tool: "run_command"),
            try real("PreToolUse", tool: "ask_question", at: 1),
            try real("PostToolUse", tool: "ask_question", at: 2),
        ]
        let snapshot = try #require(try machine(lines).snapshots(at: t0.addingTimeInterval(3)).first)
        #expect(snapshot.state == .working(since: t0.addingTimeInterval(2)))
        #expect(snapshot.lastAction == "run_command")
    }

    /// A tool call without a name (or without `toolCall`) still means work, and keeps the action already shown.
    @Test func unnamedToolKeepsThePreviousAction() throws {
        var unnamed = try object("pre-tool-use")
        unnamed["toolCall"] = ["id": "call-0002"]
        var missing = try object("post-tool-use")
        missing["toolCall"] = nil
        let lines = [
            try real("PreToolUse", tool: "run_command"),
            try line("PreToolUse", try JSONSerialization.data(withJSONObject: unnamed), at: 1),
            try line("PostToolUse", try JSONSerialization.data(withJSONObject: missing), at: 2),
        ]
        let snapshot = try #require(try machine(lines).snapshots(at: t0.addingTimeInterval(3)).first)
        #expect(snapshot.state == .working(since: t0))
        #expect(snapshot.lastAction == "run_command")
    }

    @Test func backgroundStopStaysWorking() throws {
        let lines = [try real("PreInvocation"), try real("Stop", fullyIdle: false, at: 1)]
        #expect(try state(lines) == .working(since: t0))
    }

    @Test func canceledStopGoesIdle() throws {
        let lines = [try real("PreInvocation"), try line("Stop", fixture: "stop-canceled", at: 1)]
        #expect(try state(lines) == .idle(since: t0.addingTimeInterval(1)))
    }

    @Test func errorStopFails() throws {
        let lines = [try real("PreInvocation"), try line("Stop", fixture: "stop-error", at: 1)]
        #expect(try state(lines) == .failed(since: t0.addingTimeInterval(1)))
    }

    @Test func idleStopIsReady() throws {
        let lines = [try real("PreInvocation"), try real("Stop", fullyIdle: true, at: 1)]
        #expect(try state(lines) == .ready(since: t0.addingTimeInterval(1)))
    }

    @Test func duplicateEventsAreIdempotent() throws {
        let sequence = [
            try real("SessionStart"),
            try real("PreInvocation", at: 1),
            try real("PreToolUse", tool: "ask_question", at: 2),
            try real("PostToolUse", tool: "ask_question", at: 3),
            try real("PreToolUse", tool: "run_command", at: 4),
            try real("PostToolUse", tool: "run_command", at: 5),
            try real("Stop", fullyIdle: false, at: 6),
            try line("Stop", fixture: "stop-error", at: 7),
        ]
        for count in 1...sequence.count {
            let prefix = Array(sequence.prefix(count))
            let doubled = prefix.flatMap { [$0, $0] }
            #expect(try machine(doubled) == machine(prefix), "after \(count) events")
        }
    }

    @Test func firstEventWithoutSessionStartCreatesTheSession() throws {
        let snapshots = try machine([try real("PreToolUse", tool: "run_command", at: 1)]).snapshots(at: t0.addingTimeInterval(2))
        let snapshot = try #require(snapshots.first)
        #expect(snapshots.count == 1)
        #expect(snapshot.id == "antigravity:\(conversationId)")
        #expect(snapshot.state == .working(since: t0.addingTimeInterval(1)))
        #expect(snapshot.project == "")
        #expect(snapshot.title == "Conversazione 000000")
        #expect(snapshot.lastAction == "run_command")
    }
}
