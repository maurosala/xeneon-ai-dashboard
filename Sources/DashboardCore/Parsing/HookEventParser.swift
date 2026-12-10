import Foundation

/// Parses one line of `hook-events.jsonl`: `{"ts":<epoch s>,"event":"<HookEventName>","provider":"codex"?,"payload":<kept fields>}`.
/// Never throws: malformed lines, untracked events and payloads without a session id yield nil.
/// A non-empty `agent_id` marks the event as coming from a subagent (Ruling R11); its absence is the main session.
/// Antigravity lines (`"provider":"antigravity"`) are keyed by `conversationId` and mapped by `AntigravityHookMapping`.
public enum HookEventParser {
    private struct Mapped {
        let sessionId: String
        let project: String
        let kind: SessionEvent.Kind
        let isFromSubagent: Bool
        var action: String?
    }

    public static func parse(line: String) -> SessionEvent? {
        guard let data = line.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawLine.self, from: data),
              let ts = raw.ts,
              let name = raw.event,
              let provider = provider(of: raw),
              let mapped = mapped(provider: provider, name: name, raw: raw)
        else { return nil }
        return SessionEvent(
            provider: provider, sessionId: mapped.sessionId, project: mapped.project,
            timestamp: Date(timeIntervalSince1970: ts), kind: mapped.kind, isFromSubagent: mapped.isFromSubagent,
            action: mapped.action)
    }

    private static func mapped(provider: Provider, name: String, raw: RawLine) -> Mapped? {
        switch provider {
        case .claude, .codex:
            guard let payload = raw.payload, let sessionId = payload.session_id,
                  let (kind, isFromSubagent) = provider == .claude ? claude(name, payload) : codex(name, payload)
            else { return nil }
            let project = payload.cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
            return Mapped(sessionId: sessionId, project: project, kind: kind, isFromSubagent: isFromSubagent,
                          action: provider == .codex ? codexAction(name, payload) : nil)
        case .antigravity:
            guard let payload = raw.antigravityPayload,
                  let sessionId = AntigravityHookMapping.sessionId(payload),
                  let kind = AntigravityHookMapping.kind(event: name, payload: payload)
            else { return nil }
            return Mapped(sessionId: sessionId, project: AntigravityHookMapping.project(payload), kind: kind, isFromSubagent: false)
        }
    }

    /// A line without `provider` was written by the Claude relay; an unknown provider is not ours to read.
    private static func provider(of raw: RawLine) -> Provider? {
        guard let name = raw.provider else { return .claude }
        return HookRelayKeys.providerArguments[name]
    }

    /// A non-empty `agent_id` marks the event as coming from a subagent (Ruling R11).
    private static func claude(_ name: String, _ payload: RawPayload) -> (SessionEvent.Kind, Bool)? {
        guard let event = ClaudeHookEvent(rawValue: name), let kind = claudeKind(for: event, payload: payload) else { return nil }
        return (kind, !(payload.agent_id ?? "").isEmpty)
    }

    /// The events added in phase 4 (`PermissionRequest`, `PostToolUse`, `PostToolUseFailure`, `StopFailure`) are
    /// subscribed but not mapped yet: they parse to nil.
    private static func claudeKind(for event: ClaudeHookEvent, payload: RawPayload) -> SessionEvent.Kind? {
        switch event {
        case .userPromptSubmit: return .promptSubmitted
        case .preToolUse: return .toolStarted(payload.tool_name ?? "")
        case .notification:
            return .notification(isPermission(payload) ? .permission : .question)
        case .stop: return .stopped
        case .sessionStart: return .started
        case .sessionEnd: return .ended
        case .permissionRequest, .postToolUse, .postToolUseFailure, .stopFailure: return nil
        }
    }

    /// `PostToolUse` means the approved tool ran, so the session is working again. The `request_permissions` tool is
    /// an approval wait (`PreToolUse`), and its `PostToolUse` the user's answer: working again with the last action
    /// unchanged. Subagent start and stop only show life: they never move the main session out of a wait.
    private static func codex(_ name: String, _ payload: RawPayload) -> (SessionEvent.Kind, Bool)? {
        guard let event = CodexHookEvent(rawValue: name) else { return nil }
        let tool = payload.tool_name ?? ""
        let isPermissionTool = tool == CodexHooksKeys.requestPermissionsTool
        switch event {
        case .sessionStart: return (.started, false)
        case .sessionEnd: return (.ended, false)
        case .userPromptSubmit: return (.promptSubmitted, false)
        case .preToolUse: return (isPermissionTool ? .notification(.permission) : .toolStarted(tool), false)
        case .postToolUse: return (isPermissionTool ? .promptSubmitted : .toolStarted(tool), false)
        case .permissionRequest: return (.notification(.permission), false)
        case .stop: return (.stopped, false)
        case .interrupt: return (.interrupted, false)
        case .subagentStart, .subagentStop: return (.heartbeat, true)
        }
    }

    /// M2: the `request_permissions` wait names that tool as the session's last action (its kind carries none), so the
    /// detail shows what the session waits on instead of the previous turn's tool.
    private static func codexAction(_ name: String, _ payload: RawPayload) -> String? {
        guard CodexHookEvent(rawValue: name) == .preToolUse,
              payload.tool_name == CodexHooksKeys.requestPermissionsTool else { return nil }
        return CodexHooksKeys.requestPermissionsTool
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
    /// `payload` of an Antigravity line, read with its camelCase keys and nested `toolCall` (`payload` is then nil).
    let antigravityPayload: AntigravityHookPayload?

    // Payload is a string when the hook stdin was not JSON; tolerate it.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ts = try? c.decode(Double.self, forKey: .ts)
        event = try? c.decode(String.self, forKey: .event)
        provider = try? c.decode(String.self, forKey: .provider)
        let isAntigravity = provider == HookRelayKeys.antigravityArgument
        payload = isAntigravity ? nil : try? c.decode(RawPayload.self, forKey: .payload)
        antigravityPayload = isAntigravity ? try? c.decode(AntigravityHookPayload.self, forKey: .payload) : nil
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
