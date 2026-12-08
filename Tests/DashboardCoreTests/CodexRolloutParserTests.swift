import Foundation
import Testing
@testable import DashboardCore

struct CodexRolloutParserTests {
    private func lines() throws -> [String] {
        let url = try #require(Bundle.module.url(forResource: "codex-rollout", withExtension: "jsonl", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    private func parserAfterMeta() throws -> CodexRolloutParser {
        var parser = CodexRolloutParser()
        _ = parser.parse(line: try lines()[0])
        return parser
    }

    @Test func sessionMetaSetsSessionAndProject() throws {
        let parser = try parserAfterMeta()
        #expect(parser.sessionId == "00000000-0000-4000-8000-000000000001")
        #expect(parser.project == "mock-project")
    }

    @Test func tokenCountYieldsUsageWithCachedSubtracted() throws {
        var parser = try parserAfterMeta()
        let parsed = parser.parse(line: try lines()[2])
        let record = try #require(parsed.compactMap { if case .usage(let u) = $0 { u } else { nil } }.first)
        #expect(record.id == "codex:00000000-0000-4000-8000-000000000001:21")
        #expect(record.provider == .codex)
        #expect(record.project == "mock-project")
        #expect(record.tokens.input == 29_151)
        #expect(record.tokens.cacheRead == 13_312)
        #expect(record.tokens.cacheCreation == 0)
        #expect(record.tokens.output == 277)
        #expect(record.tokens.effectiveTotal == 29_428)
        #expect(record.timestamp == TimestampParser.parse("2026-12-08T07:41:47.465Z"))
    }

    @Test func cachedGreaterThanInputClampsToZero() throws {
        var parser = try parserAfterMeta()
        let line = #"{"timestamp":"2026-12-08T07:41:47Z","ordinal":5,"type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":10,"cached_input_tokens":50,"output_tokens":1}}}}"#
        let record = try #require(parser.parse(line: line).compactMap { if case .usage(let u) = $0 { u } else { nil } }.first)
        #expect(record.tokens.input == 0)
        #expect(record.tokens.cacheRead == 50)
    }

    @Test func tokenCountYieldsLimitsByWindowMinutes() throws {
        var parser = try parserAfterMeta()
        let parsed = parser.parse(line: try lines()[2])
        let limits = try #require(parsed.compactMap { if case .limits(let l) = $0 { l } else { nil } }.first)
        #expect(limits.provider == .codex)
        #expect(limits.fiveHour?.usedPercent == 1.0)
        #expect(limits.fiveHour?.windowMinutes == 300)
        #expect(limits.fiveHour?.resetsAt == Date(timeIntervalSince1970: 1_796_733_705))
        #expect(limits.weekly?.windowMinutes == 10_080)
        #expect(limits.weekly?.usedPercent == 3.0)
    }

    @Test func nullInfoYieldsLimitsAndAHeartbeat() throws {
        var parser = try parserAfterMeta()
        let parsed = parser.parse(line: try lines()[3])
        #expect(parsed.count == 2)
        if case .limits(let l) = try #require(parsed.first) {
            #expect(l.fiveHour?.usedPercent == 2.0)
        } else {
            Issue.record("expected limits")
        }
        #expect(activityKinds(parsed) == [.heartbeat])
    }

    private func activityKinds(_ parsed: [CodexRolloutLine]) -> [SessionEvent.Kind] {
        parsed.compactMap { if case .activity(let event) = $0 { event.kind } else { nil } }
    }

    private func toolCall(_ type: String, name: String?, ordinal: Int = 30) -> String {
        let nameField = name.map { #","name":"\#($0)""# } ?? ""
        return #"{"timestamp":"2026-12-08T07:41:50Z","ordinal":\#(ordinal),"type":"response_item","payload":{"type":"\#(type)"\#(nameField),"call_id":"c"}}"#
    }

    @Test func toolCallsDuringATurnAreActivityWithTheirName() throws {
        var parser = try parserAfterMeta()
        _ = parser.parse(line: try lines()[1])
        #expect(activityKinds(parser.parse(line: toolCall("custom_tool_call", name: "exec"))) == [.toolStarted("exec")])
        #expect(activityKinds(parser.parse(line: toolCall("function_call", name: "shell"))) == [.toolStarted("shell")])
        #expect(activityKinds(parser.parse(line: toolCall("local_shell_call", name: nil))) == [.heartbeat])
        #expect(activityKinds(parser.parse(line: toolCall("custom_tool_call_output", name: nil))).isEmpty)
        #expect(activityKinds(parser.parse(line: try lines()[2])) == [.heartbeat])
    }

    @Test func linesAfterTaskCompleteGiveUsageButNoActivityUntilTheNextTurn() throws {
        var parser = try parserAfterMeta()
        let all = try lines()
        _ = parser.parse(line: all[1])
        #expect(activityKinds(parser.parse(line: all[5])) == [.stopped])

        let lateCount = parser.parse(line: all[2])
        #expect(activityKinds(lateCount).isEmpty)
        #expect(lateCount.contains { if case .usage = $0 { true } else { false } })
        #expect(activityKinds(parser.parse(line: toolCall("custom_tool_call", name: "exec"))).isEmpty)

        #expect(activityKinds(parser.parse(line: all[1])) == [.promptSubmitted])
        #expect(activityKinds(parser.parse(line: all[2])) == [.heartbeat])
    }

    @Test func windowsAreMatchedByMinutesNotPosition() throws {
        var parser = try parserAfterMeta()
        let line = #"{"timestamp":"2026-12-08T07:41:47Z","ordinal":6,"type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":{"primary":{"used_percent":9.0,"window_minutes":10080,"resets_at":1796981097}}}}"#
        guard case .limits(let l) = try #require(parser.parse(line: line).first) else { Issue.record("expected limits"); return }
        #expect(l.fiveHour == nil)
        #expect(l.weekly?.usedPercent == 9.0)
    }

    @Test func taskEventsYieldActivity() throws {
        var parser = try parserAfterMeta()
        let all = try lines()
        guard case .activity(let started) = try #require(parser.parse(line: all[1]).first) else { Issue.record("expected activity"); return }
        #expect(started.kind == .promptSubmitted)
        #expect(started.provider == .codex)
        #expect(started.project == "mock-project")
        #expect(started.sessionId == "00000000-0000-4000-8000-000000000001")
        guard case .activity(let done) = try #require(parser.parse(line: all[5]).first) else { Issue.record("expected activity"); return }
        #expect(done.kind == .stopped)
    }

    @Test func unrelatedAndGarbageLinesYieldNothing() throws {
        var parser = try parserAfterMeta()
        #expect(parser.parse(line: try lines()[4]).isEmpty)
        #expect(parser.parse(line: "{not json").isEmpty)
        #expect(parser.parse(line: "").isEmpty)
    }

    @Test func linesBeforeSessionMetaAreIgnored() throws {
        var parser = CodexRolloutParser()
        let all = try lines()
        #expect(parser.parse(line: all[1]).isEmpty)
        #expect(parser.parse(line: all[2]).isEmpty)
        #expect(parser.sessionId == nil)
    }
}
