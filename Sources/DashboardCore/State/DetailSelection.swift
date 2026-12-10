import Foundation

/// How the detail panel picks what it shows. `.follow` is AUTO; `.pinned` and `.overview` are MANUAL.
public enum DetailMode: Equatable, Sendable {
    /// AUTO: `SupervisionPriority.candidate` (P0-P3), else the overview.
    case follow
    /// MANUAL on a tapped session: a second tap on its row while the detail is on screen (wide layout,
    /// `mode(afterTapping:current:isDetailShown:)`), closing the detail panel (✕ or "‹ Sessions", medium and narrow
    /// layouts) or the session disappearing (or being hidden) unpins it.
    case pinned(sessionID: String)
    /// MANUAL with nothing picked: the overview. Where the detail starts, and stays, with supervision off.
    case overview
    /// Statistics pinned from the top bar; left by a second STATISTICS press or a row tap.
    case statistics
}

public enum DetailContent: Equatable, Sendable {
    case session(SessionSnapshot)
    /// The summary ("SYSTEM OPERATIONAL"): AUTO with no candidate, or MANUAL with nothing picked.
    case overview
    case statistics
    case noProviders
}

/// What the detail shows, without its data: the detail content transitions only when this changes (another
/// session, or the same session becoming or leaving a request), never on a refresh of the same content.
public enum DetailContentKind: Hashable, Sendable {
    case request(sessionID: String)
    case session(sessionID: String)
    case overview
    case statistics
    case noProviders
}

extension DetailContent {
    public var kind: DetailContentKind {
        switch self {
        case .session(let session) where session.state.statusKind.isRequest: .request(sessionID: session.id)
        case .session(let session): .session(sessionID: session.id)
        case .overview: .overview
        case .statistics: .statistics
        case .noProviders: .noProviders
        }
    }
}

public enum DetailSelection {
    /// `state` is the already projected state (`VisibleProjection`), so a pinned session of a hidden provider is simply
    /// absent. `visible` is the set the projection used: empty means `noProviders`. `shown` is the session on screen
    /// now, so AUTO stays on it within its level (`SupervisionPriority.candidate`).
    ///
    /// The returned mode is the one to store. A vanished pinned session returns to `initialMode(supervisionEnabled:)`:
    /// AUTO when supervision is on, the overview when it is off. With supervision off, `.follow` (a second tap on the
    /// pinned row, closing the detail overlay) also resolves to the overview, so AUTO never turns on by itself.
    public static func resolve(
        mode: DetailMode, state: DashboardState, visible: Set<Provider>, shown: SessionSnapshot.ID?, now: Date,
        supervisionEnabled: Bool
    ) -> (content: DetailContent, mode: DetailMode) {
        let automatic = initialMode(supervisionEnabled: supervisionEnabled)
        guard !visible.isEmpty else {
            switch mode {
            case .statistics, .overview: return (.noProviders, mode)
            case .follow, .pinned: return (.noProviders, automatic)
            }
        }
        switch mode {
        case .statistics:
            return (.statistics, .statistics)
        case .overview:
            return (.overview, .overview)
        case .pinned(let sessionID):
            if let session = state.sessions.first(where: { $0.id == sessionID }) {
                return (.session(session), mode)
            }
            return resolve(
                mode: automatic, state: state, visible: visible, shown: shown, now: now,
                supervisionEnabled: supervisionEnabled
            )
        case .follow:
            guard supervisionEnabled else { return (.overview, .overview) }
            let candidate = SupervisionPriority.candidate(in: state.sessions, shown: shown, now: now)
            return (candidate.map(DetailContent.session) ?? .overview, .follow)
        }
    }

    /// Where the detail starts: AUTO with supervision on, the overview with it off.
    public static func initialMode(supervisionEnabled: Bool) -> DetailMode {
        supervisionEnabled ? .follow : .overview
    }

    /// SHOW MOST URGENT. Supervision on: back to AUTO. Off: pins `SupervisionPriority.mostUrgent` (the oldest
    /// request, else the oldest error, else AUTO's pick) and AUTO stays off; with nothing to show, the overview.
    /// `state` is projected, so a hidden provider's session is never picked. `state`, `visible` and `now` are only
    /// read when supervision is off.
    public static func afterShowMostUrgent(
        state: DashboardState, visible: Set<Provider>, now: Date, supervisionEnabled: Bool
    ) -> DetailMode {
        if supervisionEnabled { return .follow }
        guard !visible.isEmpty, let urgent = SupervisionPriority.mostUrgent(in: state.sessions, now: now) else {
            return .overview
        }
        return .pinned(sessionID: urgent.id)
    }

    /// A row tap: pins that session. A tap on the row the detail is already pinned to, while the detail is on screen,
    /// returns to following instead, as a second STATISTICS press does. With the detail hidden (medium / narrow
    /// layouts) the tap keeps the pin, so it only opens the detail again.
    public static func mode(afterTapping sessionID: String, current: DetailMode, isDetailShown: Bool) -> DetailMode {
        let pinned = DetailMode.pinned(sessionID: sessionID)
        return isDetailShown && current == pinned ? .follow : pinned
    }
}
