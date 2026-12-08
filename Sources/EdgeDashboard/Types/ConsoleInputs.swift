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

/// What the console's controls do, handed down from `AppController`; the snapshots use `.inert`.
struct ConsoleActions {
    /// STATISTICHE: pins the detail on the statistics.
    let showStatistics: @MainActor () -> Void
    /// ⚙: `open` is SwiftUI's `openSettings`, called by `AppController.showSettings(open:)`.
    let showSettings: @MainActor (_ open: () -> Void) -> Void
    /// A quota card's secondary row: that window becomes the card's ring (saved in `ConsolePreferences`).
    let selectLimit: @MainActor (LimitWindowKind, Provider) -> Void
    let windowMode: WindowModeChoice

    static let inert = ConsoleActions(
        showStatistics: {}, showSettings: { _ in }, selectLimit: { _, _ in }, windowMode: .fixed(.edge)
    )
}

/// What the quota zone shows: the projected state's cards, the window each one shows and what tapping a secondary
/// row does.
struct QuotaZoneInput {
    /// Projected (`VisibleProjection`): one card per `quotaProviders`.
    let state: DashboardState
    let preferences: ConsolePreferences
    let now: Date
    let onSelectLimit: @MainActor (LimitWindowKind, Provider) -> Void
}
