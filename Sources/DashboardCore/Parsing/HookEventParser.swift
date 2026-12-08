import Foundation

/// Parses one line of `hook-events.jsonl`: `{"ts":<epoch s>,"event":"<HookEventName>","provider":"codex"?,"payload":<kept fields>}`.
/// Never throws: malformed lines, untracked events and payloads without a session id yield nil.
/// A non-empty `agent_id` marks the event as coming from a subagent (Ruling R11); its absence is the main session.
public enum HookEventParser {
    public static func parse(line: String) -> SessionEvent? {
        guard let data = line.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawLine.self, from: data),
              let ts = raw.ts,
              let name = raw.event,
              let payload = raw.payload,
              let sessionId = payload.session_id,
              let provider = provider(of: raw)
        else { return nil }

        let project = payload.cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
        let mapped: (kind: SessionEvent.Kind, isFromSubagent: Bool)?
        switch provider {
        case .claude: mapped = claude(name, payload)
        case .codex: mapped = codex(name, payload)
        case .antigravity: mapped = nil
        }
        guard let mapped else { return nil }
        return SessionEvent(
            provider: provider, sessionId: sessionId, project: project,
            timestamp: Date(timeIntervalSince1970: ts), kind: mapped.kind, isFromSubagent: mapped.isFromSubagent)
    }

    /// A line without `provider` was written by the Claude relay; an unknown provider is not ours to read.
    private static func provider(of raw: RawLine) -> Provider? {
        guard let name = raw.provider else { return .claude }
        return HookRelayKeys.providerArguments[name]
    }

    /// A non-empty `agent_id` marks the event as coming from a subagent (Ruling R11).
    private static func claude(_ name: String, _ payload: RawPayload) -> (SessionEvent.Kind, Bool)? {
        guard let event = ClaudeHookEvent(rawValue: name) else { return nil }
        return (claudeKind(for: event, payload: payload), !(payload.agent_id ?? "").isEmpty)
    }

    private static func claudeKind(for event: ClaudeHookEvent, payload: RawPayload) -> SessionEvent.Kind {
        switch event {
        case .userPromptSubmit: return .promptSubmitted
        case .preToolUse: return .toolStarted(payload.tool_name ?? "")
        case .notification:
            return .notification(isPermission(payload) ? .permission : .question)
        case .stop: return .stopped
        case .sessionStart: return .started
        case .sessionEnd: return .ended
        }
    }

    /// `PostToolUse` means the approved tool ran, so the session is working again. Subagent start and stop only
    /// show life: they never move the main session out of a wait.
    private static func codex(_ name: String, _ payload: RawPayload) -> (SessionEvent.Kind, Bool)? {
        guard let event = CodexHookEvent(rawValue: name) else { return nil }
        switch event {
        case .sessionStart: return (.started, false)
        case .sessionEnd: return (.ended, false)
        case .userPromptSubmit: return (.promptSubmitted, false)
        case .preToolUse, .postToolUse: return (.toolStarted(payload.tool_name ?? ""), false)
        case .permissionRequest: return (.notification(.permission), false)
        case .stop: return (.stopped, false)
        case .interrupt: return (.interrupted, false)
        case .subagentStart, .subagentStop: return (.heartbeat, true)
        }
    }

    /// `notification_type` (recent Claude Code versions) or, failing that, the message text.
    private static func isPermission(_ payload: RawPayload) -> Bool {
        payload.notification_type == ClaudeIntegrationKeys.permissionNotificationType
            || payload.message?.localizedCaseInsensitiveContains(ClaudeIntegrationKeys.permissionKeyword) == true
    }
}

private struct RawLine: Decodable {
    let ts: Double?
    let event: String?
    let provider: String?
    let payload: RawPayload?

    // Payload is a string when the hook stdin was not JSON; tolerate it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ts = try? c.decode(Double.self, forKey: .ts)
        event = try? c.decode(String.self, forKey: .event)
        provider = try? c.decode(String.self, forKey: .provider)
        payload = try? c.decode(RawPayload.self, forKey: .payload)
    }
    enum CodingKeys: String, CodingKey { case ts, event, provider, payload }
}

private struct RawPayload: Decodable {
    let session_id: String?
    let cwd: String?
    let tool_name: String?
    let message: String?
    let notification_type: String?
    let agent_id: String?
}
