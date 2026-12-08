import Foundation
import Testing
@testable import DashboardCore

struct ClaudeTranscriptParserTests {
    private func lines() throws -> [String] {
        let url = try #require(Bundle.module.url(forResource: "claude-transcript", withExtension: "jsonl", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    private func usages(_ parsed: [ClaudeTranscriptLine]) -> [UsageRecord] {
        parsed.compactMap { if case .usage(let u) = $0 { u } else { nil } }
    }

    @Test func parsesAssistantUsage() throws {
        let record = try #require(usages(ClaudeTranscriptParser.parse(line: try lines()[1])).first)
        #expect(record.id == "claude:msg_01AAAAAAAAAAAAAAAAAAAAAA")
        #expect(record.provider == .claude)
        #expect(record.project == "chat.anomaleet.com")
        #expect(record.tokens.effectiveTotal == 89_615)
        #expect(record.tokens.reasoning == 614)
        #expect(record.tokens.cacheRead == 0)
    }

    @Test func missingOptionalFieldsAreZero() throws {
        let record = try #require(usages(ClaudeTranscriptParser.parse(line: try lines()[4])).first)
        #expect(record.tokens.reasoning == 0)
        #expect(record.tokens.cacheRead == 90_000)
        #expect(record.tokens.effectiveTotal == 123)
    }

    @Test func duplicateMessageLinesShareId() throws {
        let l = try lines()
        let a = usages(ClaudeTranscriptParser.parse(line: l[1]))
        let b = usages(ClaudeTranscriptParser.parse(line: l[2]))
        #expect(a.first?.id == b.first?.id)
        #expect(a.first?.tokens == b.first?.tokens)
    }

    @Test func ignoresUserAndMalformedLines() throws {
        let l = try lines()
        #expect(ClaudeTranscriptParser.parse(line: l[0]).isEmpty)
        #expect(ClaudeTranscriptParser.parse(line: l[3]).isEmpty)
        #expect(ClaudeTranscriptParser.parse(line: "").isEmpty)
    }

    @Test func toolUseLineYieldsActivity() throws {
        let parsed = ClaudeTranscriptParser.parse(line: try lines()[2])
        let events = parsed.compactMap { if case .activity(let e) = $0 { e } else { nil } }
        let event = try #require(events.first)
        #expect(event.kind == .toolStarted("Bash"))
        #expect(event.project == "chat.anomaleet.com")
        #expect(event.timestamp == ISO8601DateFormatter.fractional.date(from: "2026-12-08T10:45:10.885Z"))
    }

    @Test func textOnlyLineHasNoActivity() throws {
        let parsed = ClaudeTranscriptParser.parse(line: try lines()[1])
        #expect(parsed.count == 1)
    }
}

private extension ISO8601DateFormatter {
    static var fractional: ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }
}
