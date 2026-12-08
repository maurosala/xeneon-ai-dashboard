/// How the detail panel picks what it shows.
public enum DetailMode: Equatable, Sendable {
    /// Automatic: the most urgent request, else the most recent working session, else statistics.
    case follow
    /// A tapped session: only "Segui automaticamente" or the session disappearing (or being hidden) unpins it.
    case pinned(sessionID: String)
    /// Statistics pinned from the top bar; left only by "Segui automaticamente" or a row tap.
    case statistics
}

public enum DetailContent: Equatable, Sendable {
    case session(SessionSnapshot)
    case statistics
    case noProviders
}

public enum DetailSelection {
    /// `state` is the already projected state (`VisibleProjection`), so a pinned session of a hidden provider is simply
    /// absent. `visible` is the set the projection used: empty means `noProviders`. Visible providers with no sessions
    /// give `.statistics`. The returned mode is the one to store: a vanished pinned session returns to `.follow`.
    /// Urgent request: the waiting session with the oldest `since`. Most recent working: the working session with the
    /// latest `since` (both via `SessionSnapshot.isOrderedBefore`).
    public static func resolve(
        mode: DetailMode, state: DashboardState, visible: Set<Provider>
    ) -> (content: DetailContent, mode: DetailMode) {
        guard !visible.isEmpty else {
            if case .statistics = mode { return (.noProviders, .statistics) }
            return (.noProviders, .follow)
        }
        switch mode {
        case .statistics:
            return (.statistics, .statistics)
        case .pinned(let sessionID):
            if let session = state.sessions.first(where: { $0.id == sessionID }) {
                return (.session(session), mode)
            }
            return (follow(state), .follow)
        case .follow:
            return (follow(state), .follow)
        }
    }

    private static func follow(_ state: DashboardState) -> DetailContent {
        let ordered = state.sessions.sorted(by: SessionSnapshot.isOrderedBefore)
        if let urgent = ordered.first(where: { $0.state.isWaiting }) { return .session(urgent) }
        if let working = ordered.first(where: { $0.state.isWorking }) { return .session(working) }
        return .statistics
    }
}
