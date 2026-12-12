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
        var latest: [Provider: Date] = [:]
        return parse(line: line, updating: &latest)
    }

    /// The relay was reached even when a valid envelope cannot change the session state.
    static func parse(line: String, updating latest: inout [Provider: Date]) -> SessionEvent? {
        guard let data = line.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawLine.self, from: data),
              let ts = raw.ts, let name = raw.event, let provider = provider(of: raw)
        else { return nil }
        let timestamp = Date(timeIntervalSince1970: ts)
        latest[provider] = max(latest[provider] ?? timestamp, timestamp)
        guard let mapped = mapped(provider: provider, name: name, raw: raw) else { return nil }
        return SessionEvent(
            provider: provider, sessionId: mapped.sessionId, project: mapped.project,
            timestamp: timestamp, kind: mapped.kind, isFromSubagent: mapped.isFromSubagent,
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
                          action: provider == .codex ? codexAction(name, payload) : claudeAction(name, kind, payload))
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

    /// `AskUserQuestion` and `ExitPlanMode` are waits however they arrive (`PreToolUse`, `PermissionRequest`); their
    /// `PostToolUse` / `PostToolUseFailure` is the answer, so the session works again with its last action unchanged.
    private static func claudeKind(for event: ClaudeHookEvent, payload: RawPayload) -> SessionEvent.Kind? {
        switch event {
        case .userPromptSubmit: return .promptSubmitted
        case .preToolUse: return requestWait(payload) ?? .toolStarted(payload.tool_name ?? "")
        case .permissionRequest: return requestWait(payload) ?? .notification(.permission)
        case .postToolUse, .postToolUseFailure:
            return ClaudeHookKeys.requestTools.contains(payload.tool_name ?? "")
                ? .promptSubmitted : .toolStarted(payload.tool_name ?? "")
        case .notification: return notificationKind(payload)
        case .stop: return .stopped
        case .stopFailure: return .failed
        case .sessionStart: return .started
        case .sessionEnd: return .ended
        }
    }

    private static func requestWait(_ payload: RawPayload) -> SessionEvent.Kind? {
        switch payload.tool_name {
        case ClaudeHookKeys.askUserQuestion: .notification(.question)
        case ClaudeHookKeys.exitPlanMode: .notification(.plan)
        default: nil
        }
    }

    /// With a `notification_type`, only the types that block the session map to a wait and the others are ignored.
    /// Without one (older Claude Code) the message text decides, as it always did.
    private static func notificationKind(_ payload: RawPayload) -> SessionEvent.Kind? {
        guard let type = payload.notification_type else {
            return .notification(hasPermissionKeyword(payload) ? .permission : .question)
        }
        if type == ClaudeHookKeys.permissionPromptNotification {
            if let tool = tools(named: payload.message) { return .notification(tool) }
            return .notification(.permission)
        }
        if ClaudeHookKeys.questionNotifications.contains(type) { return .notification(.question) }
        if ClaudeHookKeys.dialogNotifications.contains(type) { return .notification(.dialog) }
        return nil
    }

    /// "Claude needs your permission to use AskUserQuestion" is a question and "Claude Code needs your approval for the
    /// plan" a plan, not permission waits.
    private static func tools(named message: String?) -> WaitReason? {
        guard let message else { return nil }
        if message.contains(ClaudeHookKeys.askUserQuestion) { return .question }
        if message.contains(ClaudeHookKeys.exitPlanMode) || message.contains(ClaudeHookKeys.planApprovalMessage) { return .plan }
        return nil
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

    /// A permission request names its tool, so its wait can pair with the tool's own start (`ClaudePermissionPairing`).
    /// Question and plan waits name none: they are not permissions.
    private static func claudeAction(_ name: String, _ kind: SessionEvent.Kind, _ payload: RawPayload) -> String? {
        guard ClaudeHookEvent(rawValue: name) == .permissionRequest, kind == .notification(.permission),
              let tool = payload.tool_name, !tool.isEmpty else { return nil }
        return tool
    }

    private static func hasPermissionKeyword(_ payload: RawPayload) -> Bool {
        payload.message?.localizedCaseInsensitiveContains(ClaudeIntegrationKeys.permissionKeyword) == true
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
