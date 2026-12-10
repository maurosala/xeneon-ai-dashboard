/// How the detail panel picks what it shows.
public enum DetailMode: Equatable, Sendable {
    /// Automatic: the most urgent request, else the most recent working session, else statistics.
    case follow
    /// A tapped session: a second tap on its row while the detail is on screen (wide layout,
    /// `mode(afterTapping:current:isDetailShown:)`), closing the detail panel (✕ or "‹ Sessions", medium and narrow
    /// layouts) or the session disappearing (or being hidden) unpins it.
    case pinned(sessionID: String)
    /// Statistics pinned from the top bar; left by a second STATISTICS press or a row tap.
    case statistics
}

public enum DetailContent: Equatable, Sendable {
    case session(SessionSnapshot)
    case statistics
    case noProviders
}

/// What the detail shows, without its data: the detail content transitions only when this changes (another
/// session, or the same session becoming or leaving a request), never on a refresh of the same content.
public enum DetailContentKind: Hashable, Sendable {
    case request(sessionID: String)
    case session(sessionID: String)
    case statistics
    case noProviders
}

extension DetailContent {
    public var kind: DetailContentKind {
        switch self {
        case .session(let session) where session.state.statusKind.isRequest: .request(sessionID: session.id)
        case .session(let session): .session(sessionID: session.id)
        case .statistics: .statistics
        case .noProviders: .noProviders
        }
    }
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

    /// A row tap: pins that session. A tap on the row the detail is already pinned to, while the detail is on screen,
    /// returns to following instead, as a second STATISTICS press does. With the detail hidden (medium / narrow
    /// layouts) the tap keeps the pin, so it only opens the detail again.
    public static func mode(afterTapping sessionID: String, current: DetailMode, isDetailShown: Bool) -> DetailMode {
        let pinned = DetailMode.pinned(sessionID: sessionID)
        return isDetailShown && current == pinned ? .follow : pinned
    }

    private static func follow(_ state: DashboardState) -> DetailContent {
        let ordered = state.sessions.sorted(by: SessionSnapshot.isOrderedBefore)
        if let urgent = ordered.first(where: { $0.state.isWaiting }) { return .session(urgent) }
        if let working = ordered.first(where: { $0.state.isWorking }) { return .session(working) }
        return .statistics
    }
}
