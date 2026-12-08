import Foundation

public enum CodexRolloutLine: Equatable, Sendable {
    case usage(UsageRecord)
    case limits(ProviderLimits)
    case activity(SessionEvent)
}

/// Parses JSONL lines of a Codex rollout, in order. Stateful: `session_meta` (first line)
/// supplies session id and project for the following lines. Never throws: bad input yields [].
///
/// Activity: `task_started` → prompt submitted, `task_complete` → stopped. Inside a turn, tool calls
/// (`response_item` of a tool-call type, named → `toolStarted(name)`) and `token_count` lines are heartbeats
/// that keep a long turn "working". Between `task_complete` and the next `task_started` they emit nothing,
/// so a late line can never make a finished session look busy again. A parser resumed mid-file (state unknown)
/// assumes a turn is running.
public struct CodexRolloutParser: Sendable {
    public private(set) var sessionId: String?
    public private(set) var project: String?
    private var isTurnActive = true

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

        guard let sessionId, let project, let timestamp = raw.timestamp.flatMap(TimestampParser.parse) else { return [] }
        let context = LineContext(sessionId: sessionId, project: project, timestamp: timestamp)
        switch raw.type {
        case CodexRolloutKeys.eventMessageType: return eventMessage(raw: raw, payload: payload, context: context)
        case CodexRolloutKeys.responseItemType: return responseItem(payload, context: context)
        default: return []
        }
    }

    private struct LineContext {
        let sessionId: String
        let project: String
        let timestamp: Date
    }

    private mutating func eventMessage(raw: RawLine, payload: RawPayload, context: LineContext) -> [CodexRolloutLine] {
        switch payload.type {
        case CodexRolloutKeys.tokenCountType:
            let heartbeat = isTurnActive ? [activity(.heartbeat, context)] : []
            return tokenCount(raw: raw, payload: payload, context: context) + heartbeat
        case CodexRolloutKeys.taskStartedType:
            isTurnActive = true
            return [activity(.promptSubmitted, context)]
        case CodexRolloutKeys.taskCompleteType:
            isTurnActive = false
            return [activity(.stopped, context)]
        default:
            return []
        }
    }

    private func responseItem(_ payload: RawPayload, context: LineContext) -> [CodexRolloutLine] {
        guard isTurnActive, let type = payload.type, CodexRolloutKeys.toolCallTypes.contains(type) else { return [] }
        let kind: SessionEvent.Kind = payload.name.flatMap { $0.isEmpty ? nil : .toolStarted($0) } ?? .heartbeat
        return [activity(kind, context)]
    }

    private func activity(_ kind: SessionEvent.Kind, _ context: LineContext) -> CodexRolloutLine {
        .activity(SessionEvent(
            provider: .codex, sessionId: context.sessionId, project: context.project, timestamp: context.timestamp, kind: kind
        ))
    }

    private func tokenCount(raw: RawLine, payload: RawPayload, context: LineContext) -> [CodexRolloutLine] {
        let (sessionId, project, timestamp) = (context.sessionId, context.project, context.timestamp)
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
                    provider: .codex, fiveHour: fiveHour, weekly: weekly, observedAt: timestamp,
                    source: .codexRollout)))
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
    let name: String?
    let session_id: String?
    let cwd: String?
    let info: RawInfo?
    let rate_limits: RawRateLimits?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try? c.decode(String.self, forKey: .type)
        name = try? c.decode(String.self, forKey: .name)
        session_id = try? c.decode(String.self, forKey: .session_id)
        cwd = try? c.decode(String.self, forKey: .cwd)
        info = try? c.decode(RawInfo.self, forKey: .info)
        rate_limits = try? c.decode(RawRateLimits.self, forKey: .rate_limits)
    }
    enum CodingKeys: String, CodingKey { case type, name, session_id, cwd, info, rate_limits }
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
