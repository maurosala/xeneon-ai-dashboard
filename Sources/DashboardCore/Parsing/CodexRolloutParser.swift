import Foundation

public enum CodexRolloutLine: Equatable, Sendable {
    case usage(UsageRecord)
    case limits(ProviderLimits)
    case activity(SessionEvent)
}

/// Parses JSONL lines of a Codex rollout, in order. Stateful: `session_meta` (first line)
/// supplies session id and project for the following lines. Never throws: bad input yields [].
public struct CodexRolloutParser: Sendable {
    public private(set) var sessionId: String?
    public private(set) var project: String?

    public init() {}

    public mutating func parse(line: String) -> [CodexRolloutLine] {
        guard let data = line.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawLine.self, from: data),
              let payload = raw.payload
        else { return [] }

        if raw.type == CodexRolloutKeys.sessionMetaType {
            if let id = payload.session_id {
                sessionId = id
                project = payload.cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
            }
            return []
        }

        guard raw.type == CodexRolloutKeys.eventMessageType,
              let sessionId, let project,
              let timestamp = raw.timestamp.flatMap(TimestampParser.parse)
        else { return [] }

        switch payload.type {
        case CodexRolloutKeys.tokenCountType:
            return tokenCount(raw: raw, payload: payload, sessionId: sessionId, project: project, timestamp: timestamp)
        case CodexRolloutKeys.taskStartedType:
            return [activity(.promptSubmitted, sessionId, project, timestamp)]
        case CodexRolloutKeys.taskCompleteType:
            return [activity(.stopped, sessionId, project, timestamp)]
        default:
            return []
        }
    }

    private func activity(_ kind: SessionEvent.Kind, _ sessionId: String, _ project: String, _ timestamp: Date) -> CodexRolloutLine {
        .activity(SessionEvent(provider: .codex, sessionId: sessionId, project: project, timestamp: timestamp, kind: kind))
    }

    private func tokenCount(raw: RawLine, payload: RawPayload, sessionId: String, project: String, timestamp: Date) -> [CodexRolloutLine] {
        var result: [CodexRolloutLine] = []

        if let usage = payload.info?.last_token_usage, let ordinal = raw.ordinal {
            let cached = usage.cached_input_tokens ?? 0
            let tokens = TokenUsage(
                input: max(0, (usage.input_tokens ?? 0) - cached),
                cacheCreation: 0,
                cacheRead: cached,
                output: usage.output_tokens ?? 0,
                reasoning: usage.reasoning_output_tokens ?? 0)
            let id = CodexRolloutKeys.idPrefix + sessionId + CodexRolloutKeys.idSeparator + String(ordinal)
            result.append(.usage(UsageRecord(
                id: id, provider: .codex, sessionId: sessionId, project: project,
                timestamp: timestamp, tokens: tokens)))
        }

        if let rates = payload.rate_limits {
            let windows = [rates.primary, rates.secondary].compactMap { $0?.window }
            let fiveHour = windows.first { $0.windowMinutes == CodexRolloutKeys.fiveHourWindowMinutes }
            let weekly = windows.first { $0.windowMinutes == CodexRolloutKeys.weeklyWindowMinutes }
            if fiveHour != nil || weekly != nil {
                result.append(.limits(ProviderLimits(
                    provider: .codex, fiveHour: fiveHour, weekly: weekly, observedAt: timestamp)))
            }
        }
        return result
    }
}

private struct RawLine: Decodable {
    let type: String?
    let timestamp: String?
    let ordinal: Int?
    let payload: RawPayload?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try? c.decode(String.self, forKey: .type)
        timestamp = try? c.decode(String.self, forKey: .timestamp)
        ordinal = try? c.decode(Int.self, forKey: .ordinal)
        payload = try? c.decode(RawPayload.self, forKey: .payload)
    }
    enum CodingKeys: String, CodingKey { case type, timestamp, ordinal, payload }
}

private struct RawPayload: Decodable {
    let type: String?
    let session_id: String?
    let cwd: String?
    let info: RawInfo?
    let rate_limits: RawRateLimits?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try? c.decode(String.self, forKey: .type)
        session_id = try? c.decode(String.self, forKey: .session_id)
        cwd = try? c.decode(String.self, forKey: .cwd)
        info = try? c.decode(RawInfo.self, forKey: .info)
        rate_limits = try? c.decode(RawRateLimits.self, forKey: .rate_limits)
    }
    enum CodingKeys: String, CodingKey { case type, session_id, cwd, info, rate_limits }
}

private struct RawInfo: Decodable {
    let last_token_usage: RawTokenUsage?
}

private struct RawTokenUsage: Decodable {
    let input_tokens: Int?
    let cached_input_tokens: Int?
    let output_tokens: Int?
    let reasoning_output_tokens: Int?
}

private struct RawRateLimits: Decodable {
    let primary: RawWindow?
    let secondary: RawWindow?
}

private struct RawWindow: Decodable {
    let used_percent: Double?
    let window_minutes: Int?
    let resets_at: Double?

    var window: LimitWindow? {
        guard let used_percent, let window_minutes, let resets_at else { return nil }
        return LimitWindow(usedPercent: used_percent, windowMinutes: window_minutes,
                           resetsAt: Date(timeIntervalSince1970: resets_at))
    }
}
