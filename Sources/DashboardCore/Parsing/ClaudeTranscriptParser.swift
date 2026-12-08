import Foundation

public enum ClaudeTranscriptLine: Equatable, Sendable {
    case usage(UsageRecord)
    case activity(SessionEvent)
}

/// Parses one JSONL line of a Claude Code transcript. Never throws: bad input yields [].
/// Subagent lines (`isSidechain: true`) yield usage only: subagent activity must not change the session state (Ruling R11).
public enum ClaudeTranscriptParser {
    public static func parse(line: String) -> [ClaudeTranscriptLine] {
        guard let data = line.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawLine.self, from: data),
              raw.type == ClaudeTranscriptKeys.assistantType,
              let message = raw.message,
              let timestamp = raw.timestamp.flatMap(TimestampParser.parse),
              let sessionId = raw.sessionId
        else { return [] }

        let project = raw.cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        var result: [ClaudeTranscriptLine] = []

        if let id = message.id, let usage = message.usage {
            let tokens = TokenUsage(
                input: usage.input_tokens ?? 0,
                cacheCreation: usage.cache_creation_input_tokens ?? 0,
                cacheRead: usage.cache_read_input_tokens ?? 0,
                output: usage.output_tokens ?? 0,
                reasoning: usage.output_tokens_details?.thinking_tokens ?? 0
            )
            result.append(.usage(UsageRecord(
                id: ClaudeTranscriptKeys.idPrefix + id, provider: .claude, sessionId: sessionId,
                project: project, timestamp: timestamp, tokens: tokens)))
        }

        guard raw.isSidechain != true else { return result }
        for block in message.content ?? [] where block.type == ClaudeTranscriptKeys.toolUseBlockType {
            guard let name = block.name else { continue }
            result.append(.activity(SessionEvent(
                provider: .claude, sessionId: sessionId, project: project,
                timestamp: timestamp, kind: .toolStarted(name))))
            break
        }
        return result
    }
}

private struct RawLine: Decodable {
    let type: String?
    let timestamp: String?
    let sessionId: String?
    let cwd: String?
    let isSidechain: Bool?
    let message: RawMessage?
}

private struct RawMessage: Decodable {
    let id: String?
    let usage: RawUsage?
    let content: [RawBlock]?

    // Content may be a plain string on some lines; tolerate it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try? c.decode(String.self, forKey: .id)
        usage = try? c.decode(RawUsage.self, forKey: .usage)
        content = try? c.decode([RawBlock].self, forKey: .content)
    }
    enum CodingKeys: String, CodingKey { case id, usage, content }
}

private struct RawBlock: Decodable {
    let type: String?
    let name: String?
}

private struct RawUsage: Decodable {
    let input_tokens: Int?
    let cache_creation_input_tokens: Int?
    let cache_read_input_tokens: Int?
    let output_tokens: Int?
    let output_tokens_details: Details?
    struct Details: Decodable { let thinking_tokens: Int? }
}
