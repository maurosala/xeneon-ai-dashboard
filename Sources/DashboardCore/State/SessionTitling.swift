import Foundation

/// Session titles and hidden subagents (pure): which ids to ask the providers about, and how the answers apply.
public enum SessionTitling {
    /// Names fill the sessions without one (a `claude agents` name stays); hidden sessions leave the list, so they
    /// count nowhere.
    static func apply(_ titles: SessionTitles, to sessions: [SessionSnapshot]) -> [SessionSnapshot] {
        sessions.compactMap { session in
            guard !titles.hidden.contains(session.id) else { return nil }
            guard !hasName(session), let name = titles.names[session.id] else { return session }
            var named = session
            named.name = name
            return named
        }
    }

    /// The ids of all `provider`'s sessions, named or not.
    public static func sessionIds(of provider: Provider, in sessions: [SessionSnapshot]) -> Set<String> {
        Set(sessions.filter { $0.provider == provider }.map(\.sessionId))
    }

    /// The ids of `provider`'s sessions that have no name yet.
    public static func untitledSessionIds(of provider: Provider, in sessions: [SessionSnapshot]) -> Set<String> {
        Set(sessions.filter { $0.provider == provider && !hasName($0) }.map(\.sessionId))
    }

    /// The Antigravity ids to look up in the summaries DB, sorted: those seen in `sessions` with no summary yet, or
    /// with an empty title and not a subagent's (the title appears a few seconds after the conversation starts).
    static func antigravityLookupIds(sessions: [SessionSnapshot], known: [String: AntigravityConversationSummary]) -> [String] {
        let ids = sessions.filter { $0.provider == .antigravity }.map(\.sessionId).filter { id in
            guard let summary = known[id] else { return true }
            return !summary.isFinal
        }
        return Set(ids).sorted()
    }

    /// The titles from what the providers said: Codex thread names by thread id, Antigravity summaries by
    /// conversation id (a subagent's conversation is hidden, whatever its title).
    static func titles(codexNames: [String: String], antigravity: [String: AntigravityConversationSummary]) -> SessionTitles {
        var titles = SessionTitles()
        for (id, name) in codexNames where !isBlank(name) {
            titles.names[key(.codex, id)] = name
        }
        for (id, summary) in antigravity {
            if summary.isSubagent {
                titles.hidden.insert(key(.antigravity, id))
            } else if !isBlank(summary.title) {
                titles.names[key(.antigravity, id)] = summary.title
            }
        }
        return titles
    }

    private static func key(_ provider: Provider, _ sessionId: String) -> SessionSnapshot.ID {
        "\(provider.rawValue):\(sessionId)"
    }

    private static func hasName(_ session: SessionSnapshot) -> Bool {
        !isBlank(session.name ?? "")
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
