/// What the providers say about their sessions beyond the hooks, keyed by `SessionSnapshot.ID`: session names (the
/// Codex thread name, the Antigravity conversation title) and the sessions not to show (Antigravity subagent
/// conversations). Applied by `SessionTitling.apply`; hiding only filters, collection goes on.
public struct SessionTitles: Equatable, Sendable {
    public var names: [SessionSnapshot.ID: String]
    public var hidden: Set<SessionSnapshot.ID>

    public init(names: [SessionSnapshot.ID: String] = [:], hidden: Set<SessionSnapshot.ID> = []) {
        self.names = names
        self.hidden = hidden
    }

    public static let none = SessionTitles()
}

/// One row of Antigravity's `conversation_summaries`, reduced to what the dashboard reads: the title (empty until
/// Antigravity writes it) and whether the conversation is a subagent's (`nesting_depth > 0` or a parent).
struct AntigravityConversationSummary: Equatable, Sendable {
    let title: String
    let isSubagent: Bool
}
