import Foundation

/// Reads the request text out of a Claude hook's stdin: the questions of `AskUserQuestion`, the plan of
/// `ExitPlanMode`, the command of a permission request, a notification's message, a `StopFailure`'s category and
/// details. Pure and tolerant: a field of the wrong type is skipped, never fatal. Nothing is written anywhere.
public enum ClaudeRequestExtractor {
    private typealias Keys = ClaudeRequestKeys
    private typealias Limits = RequestTextLimits

    public static func request(event: String, stdin: Data, now: Date) -> RequestText? {
        guard stdin.count <= AppConstants.hookStdinLimit,
              let object = (try? JSONSerialization.jsonObject(with: stdin)) as? [String: Any],
              let sessionId = string(object[Keys.sessionId]), !sessionId.isEmpty,
              (string(object[Keys.agentId]) ?? "").isEmpty,  // a subagent's call never speaks for the main session (R11)
              let hook = ClaudeHookEvent(rawValue: event)
        else { return nil }
        let make = { (kind: RequestText.Kind, tool: String?, questions: [RequestQuestion], text: String?,
                      failure: StopFailureKind?) in
            RequestText(
                provider: .claude, sessionId: sessionId, observedAt: now, kind: kind, toolName: tool,
                questions: questions, text: text, failure: failure)
        }
        switch hook {
        case .preToolUse, .permissionRequest:
            return toolRequest(hook, object, make)
        case .notification:
            let type = string(object[Keys.notificationType])
            guard type.map(ClaudeHookKeys.requestNotifications.contains) ?? true,
                  let message = bounded(string(object[Keys.message]), Limits.notificationMessage, singleLine: true)
            else { return nil }
            return make(.notification, nil, [], message, nil)
        case .stopFailure:
            let kind = string(object[Keys.error]).flatMap(StopFailureKind.init(rawValue:)) ?? .unknown
            let details = bounded(string(object[Keys.errorDetails]), Limits.failureDetails, singleLine: false)
            return make(.failure, nil, [], details, kind)
        case .userPromptSubmit, .stop, .sessionStart, .sessionEnd, .postToolUse, .postToolUseFailure:
            return nil
        }
    }

    private static func toolRequest(
        _ hook: ClaudeHookEvent, _ object: [String: Any],
        _ make: (RequestText.Kind, String?, [RequestQuestion], String?, StopFailureKind?) -> RequestText
    ) -> RequestText? {
        guard let tool = string(object[Keys.toolName]), !tool.isEmpty else { return nil }
        let input = object[Keys.toolInput] as? [String: Any] ?? [:]
        switch tool {
        case ClaudeHookKeys.askUserQuestion:
            let questions = questions(in: input)
            return questions.isEmpty ? nil : make(.question, tool, questions, nil, nil)
        case ClaudeHookKeys.exitPlanMode:
            guard let plan = bounded(string(input[Keys.plan]), Limits.plan, singleLine: false) else { return nil }
            return make(.plan, tool, [], plan, nil)
        default:
            guard hook == .permissionRequest else { return nil }
            let summary = Limits.toolInputSummaryKeys.lazy
                .compactMap { bounded(string(input[$0]), Limits.toolInputSummary, singleLine: false) }.first
            return make(.permission, tool, [], summary, nil)
        }
    }

    private static func questions(in input: [String: Any]) -> [RequestQuestion] {
        let raw = input[Keys.questions] as? [Any] ?? []
        return raw.lazy.compactMap { $0 as? [String: Any] }.compactMap { item -> RequestQuestion? in
            guard let question = bounded(string(item[Keys.question]), Limits.question, singleLine: false) else { return nil }
            let options = (item[Keys.options] as? [Any] ?? []).lazy
                .compactMap { ($0 as? [String: Any]).flatMap { string($0[Keys.optionLabel]) } }
                .compactMap { bounded($0, Limits.optionLabel, singleLine: true) }
            return RequestQuestion(
                header: bounded(string(item[Keys.header]), Limits.header, singleLine: true), question: question,
                options: Array(options.prefix(Limits.maxOptions)), multiSelect: item[Keys.multiSelect] as? Bool ?? false)
        }.prefix(Limits.maxQuestions).map { $0 }
    }

    private static func string(_ value: Any?) -> String? { value as? String }

    /// Trimmed and cut to `limit` characters plus the ellipsis; nil when nothing is left. A single-line field has its
    /// newlines replaced by spaces.
    private static func bounded(_ value: String?, _ limit: Int, singleLine: Bool) -> String? {
        guard var text = value else { return nil }
        if singleLine { text = String(text.map { $0.isNewline ? " " : $0 }) }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return text.count > limit ? String(text.prefix(limit)) + Limits.ellipsis : text
    }
}
