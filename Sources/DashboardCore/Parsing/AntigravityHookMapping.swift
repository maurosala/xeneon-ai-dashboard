import Foundation

/// The fields of a recorded Antigravity payload (`AntigravityPayloadFilter` output) the mapping reads. Decoding is
/// tolerant: a field with an unexpected shape is nil, it never drops the line.
struct AntigravityHookPayload: Decodable {
    private typealias K = AntigravityHooksKeys

    let conversationId: String?
    let cwd: String?
    let workspacePaths: [String]?
    let toolName: String?
    let terminationReason: String?
    let fullyIdle: Bool?

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ stringValue: String) { self.stringValue = stringValue }
        init?(stringValue: String) { self.init(stringValue) }
        init?(intValue: Int) { nil }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        conversationId = try? c.decode(String.self, forKey: Key(K.conversationId))
        cwd = try? c.decode(String.self, forKey: Key(K.cwd))
        workspacePaths = try? c.decode([String].self, forKey: Key(K.workspacePaths))
        terminationReason = try? c.decode(String.self, forKey: Key(K.terminationReason))
        fullyIdle = try? c.decode(Bool.self, forKey: Key(K.fullyIdle))
        let toolCall = try? c.nestedContainer(keyedBy: Key.self, forKey: Key(K.toolCall))
        toolName = try? toolCall?.decode(String.self, forKey: Key(K.toolCallName))
    }
}

/// Antigravity hook events → `SessionEvent` parts (docs [AG7], spec §7). Approvals are not observable (§7.5): only
/// `ask_question` makes a wait, and it is a question.
enum AntigravityHookMapping {
    private typealias K = AntigravityHooksKeys

    /// The conversation id; missing or empty → nil (the line is not readable).
    static func sessionId(_ payload: AntigravityHookPayload) -> String? {
        guard let id = payload.conversationId, !id.isEmpty else { return nil }
        return id
    }

    /// The last component of `cwd`, else of the first `workspacePaths` entry, else empty.
    static func project(_ payload: AntigravityHookPayload) -> String {
        let candidates = [payload.cwd, payload.workspacePaths?.first]
        guard let path = candidates.compactMap({ $0 }).first(where: { !$0.isEmpty }) else { return "" }
        return (path as NSString).lastPathComponent
    }

    /// Unknown event names → nil. `PostToolUse` means the tool ran: working again. The answer to `ask_question` is
    /// the user's input, not an action: working again with the last action unchanged (`.promptSubmitted`). A tool
    /// without a name is `.toolStarted("")`, which keeps the last action too (`SessionStateMachine`).
    static func kind(event name: String, payload: AntigravityHookPayload) -> SessionEvent.Kind? {
        guard let event = AntigravityHookEvent(rawValue: name) else { return nil }
        let tool = payload.toolName ?? ""
        switch event {
        case .sessionStart: return .started
        case .preInvocation: return .promptSubmitted
        case .postInvocation: return .heartbeat
        case .preToolUse: return tool == K.askQuestionTool ? .notification(.question) : .toolStarted(tool)
        case .postToolUse: return tool == K.askQuestionTool ? .promptSubmitted : .toolStarted(tool)
        case .stop: return stopKind(payload)
        }
    }

    /// The termination reason first (cancel, error); otherwise `fullyIdle: false` means work continues in the
    /// background (a heartbeat), and a fully idle or unspecified stop is a ready answer.
    private static func stopKind(_ payload: AntigravityHookPayload) -> SessionEvent.Kind {
        switch payload.terminationReason {
        case K.userCanceledReason: return .interrupted
        case K.errorReason: return .failed
        default: return payload.fullyIdle == false ? .heartbeat : .stopped
        }
    }
}
