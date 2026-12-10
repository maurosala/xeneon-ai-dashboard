import Foundation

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

    /// Nothing more to learn: a subagent's conversation (hidden, whatever its title), or one with a title.
    var isFinal: Bool { isSubagent || !title.trimmingCharacters(in: .whitespaces).isEmpty }
}

/// How a provider is asked again for a session title (`TitleLookupLedger`).
struct TitleLookupPolicy: Sendable {
    /// Shortest time between two lookups of one id (seconds); 0: at every chance.
    let minimumInterval: TimeInterval
    /// How long after the first sight of an id it is looked up (seconds).
    let window: TimeInterval
    /// Empty answers (no title yet) after which the id is no longer asked; nil: no cap.
    let maxEmptyAnswers: Int?
    /// Broken exchanges after which the id is no longer asked; nil: no cap.
    let maxFailures: Int?
    /// Ids remembered at most, settled and pending each.
    let limit: Int

    /// Codex `thread/read` (I1, M1): at every poll while the connection is live, up to 5 null answers or 2 broken
    /// exchanges, for 10 minutes.
    static let codexThreadNames = TitleLookupPolicy(
        minimumInterval: 0, window: AppConstants.titleLookupWindow,
        maxEmptyAnswers: AppConstants.codexThreadNameMaxEmptyAnswers,
        maxFailures: AppConstants.codexThreadNameMaxFailures, limit: AppConstants.codexThreadNameAskLimit
    )

    /// Antigravity's summaries DB (M3): at most every 45 s, for 10 minutes.
    static let antigravityTitles = TitleLookupPolicy(
        minimumInterval: AppConstants.antigravityTitleLookupInterval, window: AppConstants.titleLookupWindow,
        maxEmptyAnswers: nil, maxFailures: nil, limit: AppConstants.antigravityTitleLookupLimit
    )
}
