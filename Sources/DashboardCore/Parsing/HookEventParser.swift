import Foundation

/// Parses one line of `hook-events.jsonl`: `{"ts":<epoch s>,"event":"<HookEventName>","payload":<hook stdin>}`.
/// Never throws: malformed lines, untracked events and payloads without a session id yield nil.
public enum HookEventParser {
    public static func parse(line: String) -> SessionEvent? {
        guard let data = line.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawLine.self, from: data),
              let ts = raw.ts,
              let event = raw.event.flatMap(ClaudeHookEvent.init(rawValue:)),
              let payload = raw.payload,
              let sessionId = payload.session_id
        else { return nil }

        let project = payload.cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        return SessionEvent(
            provider: .claude, sessionId: sessionId, project: project,
            timestamp: Date(timeIntervalSince1970: ts), kind: kind(for: event, payload: payload))
    }

    private static func kind(for event: ClaudeHookEvent, payload: RawPayload) -> SessionEvent.Kind {
        switch event {
        case .userPromptSubmit: return .promptSubmitted
        case .preToolUse: return .toolStarted(payload.tool_name ?? "")
        case .notification:
            let isPermission = payload.message?.localizedCaseInsensitiveContains(ClaudeIntegrationKeys.permissionKeyword) ?? false
            return .notification(isPermission ? .permission : .question, message: payload.message)
        case .stop: return .stopped
        case .sessionStart: return .started
        case .sessionEnd: return .ended
        }
    }
}

private struct RawLine: Decodable {
    let ts: Double?
    let event: String?
    let payload: RawPayload?

    // Payload is a string when the hook stdin was not JSON; tolerate it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ts = try? c.decode(Double.self, forKey: .ts)
        event = try? c.decode(String.self, forKey: .event)
        payload = try? c.decode(RawPayload.self, forKey: .payload)
    }
    enum CodingKeys: String, CodingKey { case ts, event, payload }
}

private struct RawPayload: Decodable {
    let session_id: String?
    let cwd: String?
    let tool_name: String?
    let message: String?
}
