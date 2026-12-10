import Foundation
import DashboardCore

/// The window mode as the menu bar, the settings picker and the top bar offer it: one source for all three.
struct WindowModeChoice {
    let current: WindowMode
    let isEdgeConnected: Bool
    let select: @MainActor (WindowMode) -> Void

    /// Edge needs its screen (`DisplayRules.isSelectable`).
    func isSelectable(_ mode: WindowMode) -> Bool {
        DisplayRules.isSelectable(mode, isEdgeConnected: isEdgeConnected)
    }

    /// A choice that changes nothing (the `--render-preview` snapshots).
    static func fixed(_ mode: WindowMode) -> WindowModeChoice {
        WindowModeChoice(current: mode, isEdgeConnected: true) { _ in }
    }
}

/// The app a session runs under ("Open in app"): its name, and bringing it to the front (a click only).
struct HostApplication {
    let name: String
    let activate: @MainActor () -> Void
}

/// What the console's controls do, handed down from `AppController`; the snapshots use `.inert`.
struct ConsoleActions {
    /// STATISTICS: pins the detail on the statistics (`togglingStatistics` turns a second press into "back").
    let showStatistics: @MainActor () -> Void
    /// ⚙ and "Open Settings": `open` is SwiftUI's `openSettings`, called by `AppController.showSettings(open:)`.
    let showSettings: @MainActor (_ open: () -> Void) -> Void
    /// A quota card's ⇄: the other window becomes the card's ring (saved in `ConsolePreferences`).
    let selectLimit: @MainActor (LimitWindowKind, Provider) -> Void
    let windowMode: WindowModeChoice
    /// A row tap: the detail shows that session (`SessionSnapshot.id`); `togglingPin` turns a second tap into "back".
    var pin: @MainActor (String) -> Void = { _ in }
    /// The pin as it was before `togglingPin`; `nil` until then (`pinSession` is `pin`).
    var untoggledPin: (@MainActor (String) -> Void)?
    /// Back to following the most urgent request (a second STATISTICS press or a second tap on the pinned row).
    var followAutomatically: @MainActor () -> Void = {}
    /// SHOW MOST URGENT (the MANUAL detail header): AUTO again, or with supervision off the most urgent session pinned.
    var showMostUrgent: @MainActor () -> Void = {}
    /// The app hosting a process (`ProcessAncestry`), if any: no app, no "Open in app" button.
    var hostApplication: @MainActor (Int32) -> HostApplication? = { _ in nil }

    /// An Activity Stream row tap: the detail shows that session, and a second tap keeps it there (unlike `pin`
    /// after `togglingPin`, which goes back to following).
    var pinSession: @MainActor (String) -> Void { untoggledPin ?? pin }

    static let inert = ConsoleActions(
        showStatistics: {}, showSettings: { _ in }, selectLimit: { _, _ in }, windowMode: .fixed(.edge)
    )

    /// STATISTICS as a toggle: while the statistics are on screen (`isActive`), a second press goes back to following
    /// the most urgent request and runs `leave` (the medium / narrow layouts close their detail panel this way).
    func togglingStatistics(isActive: Bool, leave: @escaping @MainActor () -> Void) -> ConsoleActions {
        guard isActive else { return self }
        var copy = ConsoleActions(
            showStatistics: { followAutomatically(); leave() }, showSettings: showSettings,
            selectLimit: selectLimit, windowMode: windowMode
        )
        copy.pin = pin
        copy.untoggledPin = untoggledPin
        copy.followAutomatically = followAutomatically
        copy.showMostUrgent = showMostUrgent
        copy.hostApplication = hostApplication
        return copy
    }

    /// A row tap as a toggle (`DetailSelection.mode(afterTapping:current:isDetailShown:)`): while the detail is on
    /// screen, a second tap on the pinned row goes back to following the most urgent request.
    func togglingPin(current: DetailMode, isDetailShown: Bool) -> ConsoleActions {
        var copy = self
        copy.untoggledPin = pinSession
        copy.pin = { id in
            if DetailSelection.mode(afterTapping: id, current: current, isDetailShown: isDetailShown) == .follow {
                followAutomatically()
            } else {
                pin(id)
            }
        }
        return copy
    }

    /// The same actions, each also running `extra` after it (the layouts open their detail panel this way).
    func opening(detail extra: @escaping @MainActor () -> Void) -> ConsoleActions {
        var copy = ConsoleActions(
            showStatistics: { showStatistics(); extra() }, showSettings: showSettings, selectLimit: selectLimit,
            windowMode: windowMode
        )
        copy.pin = { id in pin(id); extra() }
        if let untoggledPin {
            copy.untoggledPin = { id in untoggledPin(id); extra() }
        }
        copy.followAutomatically = followAutomatically
        copy.showMostUrgent = showMostUrgent
        copy.hostApplication = hostApplication
        return copy
    }
}

/// What the three zones show, built once by `DashboardView` from the projected state.
struct ConsoleZones {
    /// Projected (`VisibleProjection`).
    let state: DashboardState
    let groups: SessionGroups
    let quotas: QuotaZoneInput
    let detail: DetailContent
    let detailMode: DetailMode
    /// No provider visible: "No provider selected" instead of an empty list.
    let hasNoProviders: Bool
    let now: Date
    let actions: ConsoleActions
    /// Requests that arrived after the user last chose what to see and are not on screen (`RequestAttention`): their
    /// rows are tagged NEW, the top bar's NEEDS YOU is outlined and SHOW MOST URGENT turns amber.
    var unseen: Set<SessionSnapshot.ID> = []

    /// The row a tap pinned: outlined.
    var pinnedID: String? {
        if case .pinned(let id) = detailMode { id } else { nil }
    }

    /// The session AUTO shows: outlined and marked ◉.
    var followedID: SessionSnapshot.ID? {
        guard detailMode == .follow, case .session(let session) = detail else { return nil }
        return session.id
    }

    /// The provider the session list is filtered to (`groups` already is), from the quota cards.
    var filter: ProviderFilterChoice { quotas.filter }
}

/// The session list's provider filter, as the quota cards and the sessions header's "ONLY CLAUDE" tag offer it: the
/// provider in force (`nil`: every session) and a tap on a provider's card or tag (`SessionProviderFilter.toggled`).
struct ProviderFilterChoice {
    let current: Provider?
    let toggle: @MainActor (Provider) -> Void
}

/// What the quota zone shows: the projected state's cards, the window each one shows, what ⇄ does and the provider
/// filter a card tap sets.
struct QuotaZoneInput {
    /// Projected (`VisibleProjection`): one card per `quotaProviders`.
    let state: DashboardState
    let preferences: ConsolePreferences
    let now: Date
    let onSelectLimit: @MainActor (LimitWindowKind, Provider) -> Void
    let filter: ProviderFilterChoice
}

/// How the detail panel is left: not at all (wide layout), ✕ (the panel over the sessions, medium layout) or
/// "‹ Sessions" (the full-height detail, single column). Leaving hides the panel and returns the detail to following
/// the most urgent request.
enum DetailDismissal {
    case none
    case close(@MainActor () -> Void)
    case back(@MainActor () -> Void)
}
