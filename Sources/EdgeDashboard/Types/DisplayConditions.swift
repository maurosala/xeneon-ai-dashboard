import AppKit
import SwiftUI
import DashboardCore

/// Whether the dashboard can be seen: its window's occlusion state and whether the screens are awake.
/// Published by `AnimationGate`, which owns the observers; the `claude agents` poller times its reads on it.
struct DisplayPresence: Equatable {
    var isWindowVisible: Bool
    var areDisplaysAwake: Bool
}

/// The macOS accessibility display options the dashboard adapts to (Accessibility → Display).
struct AccessibilityOptions: Equatable {
    var reduceMotion: Bool
    var reduceTransparency: Bool
    var increaseContrast: Bool

    @MainActor static var current: AccessibilityOptions {
        let workspace = NSWorkspace.shared
        return AccessibilityOptions(
            reduceMotion: workspace.accessibilityDisplayShouldReduceMotion,
            reduceTransparency: workspace.accessibilityDisplayShouldReduceTransparency,
            increaseContrast: workspace.accessibilityDisplayShouldIncreaseContrast
        )
    }
}

extension EnvironmentValues {
    /// Whether the continuous animations run, and from when. Set once by `DashboardScreen` from `AnimationGate`
    /// (snapshots set a fixed resting phase instead); paused by default.
    @Entry var hudMotion = HUDMotion()
    /// "Riduci movimento" of macOS or the "Statiche" animations (Ruling R11): no event transitions or arrival glow
    /// either (`AnimationPolicy.allowsEventTransitions`). Set by `DashboardScreen`.
    @Entry var stopsMotion = false
    /// macOS "Riduci trasparenza": surfaces are drawn opaque (the stored appearance is kept). Set by `DashboardScreen`.
    @Entry var reduceTransparency = false
    /// macOS "Aumenta contrasto": stronger borders and text. Set by `DashboardScreen`.
    @Entry var increaseContrast = false
}
