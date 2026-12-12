import AppKit
import SwiftUI
import DashboardCore

/// Window, menu bar, power and refresh settings of the app shell.
enum ShellSettings {
    // Window
    static let windowAutosaveName = "XeneonAIDashboardWindow"
    /// Smallest content in window mode: the single-column layout (quota cards, then the sessions, which scroll; the
    /// detail full height). Checked with `--render-preview`, which also renders this size.
    static let windowMinContentSize = CGSize(width: 500, height: 720)
    /// First-launch size in window mode (wide enough for the three-column layout).
    static let windowDefaultSize = CGSize(width: 1440, height: 720)
    static let windowStyle: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
    /// Window mode: the dashboard background runs under the titlebar (transparent when translucent, so the
    /// titlebar never shows through to the desktop on its own). The layout keeps out of it (safe area).
    static let windowContentStyle: NSWindow.StyleMask = .fullSizeContentView
    /// The dashboard is always dark: the title and the blur must read as dark whatever the system appearance.
    static let windowAppearance: NSAppearance.Name = .darkAqua
    static let edgeStyle: NSWindow.StyleMask = .borderless
    static let edgeCollectionBehavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary]
    /// Standard and Floating can go full screen (green button, "Tutto schermo"); the Edge strip never does.
    /// No `.canJoinAllSpaces`: floating does not imply "Su tutte le Scrivanie".
    static let windowCollectionBehavior: NSWindow.CollectionBehavior = [.fullScreenPrimary]
    /// Above the menu bar: with "Displays have separate Spaces" every screen has its own menu bar, which would
    /// otherwise hide the top of the Edge strip. The frame is confined to the Edge, so other screens are unaffected.
    static let edgeWindowLevel: NSWindow.Level = .statusBar
    static let windowLevel: NSWindow.Level = .normal
    /// Floating: above other apps' windows; back to `windowLevel` while full screen.
    static let floatingWindowLevel: NSWindow.Level = .floating

    /// A dashboard that uses an elevated level can reorder itself without covering Settings.
    static func settingsWindowLevel(mode: WindowMode, isFullScreen: Bool) -> NSWindow.Level {
        if mode == .edge { return NSWindow.Level(rawValue: edgeWindowLevel.rawValue + 1) }
        if DisplayRules.floatsAboveOthers(mode, isFullScreen: isFullScreen) {
            return NSWindow.Level(rawValue: floatingWindowLevel.rawValue + 1)
        }
        return windowLevel
    }

    // Translucent background (spec "Pannello Impostazioni"): the desktop behind the window, blurred and dark.
    static let blurMaterial: NSVisualEffectView.Material = .hudWindow
    static let blurBlending: NSVisualEffectView.BlendingMode = .behindWindow
    /// Active even while the app is in the background, which a menu-bar app almost always is.
    static let blurState: NSVisualEffectView.State = .active
    static let blurAppearance: NSAppearance.Name = .darkAqua

    // Preferences (UserDefaults keys; the appearance keys are `AppearanceKeys` in Core)
    static let windowModeKey = "windowMode"
    static let requestNotificationsKey = "requestNotifications"
    static let anthropicLimitsKey = "readAnthropicLimits"

    // Menu bar
    static let settingsShortcut = KeyboardShortcut(",", modifiers: .command)
    static let fullScreenShortcut = KeyboardShortcut("f", modifiers: [.control, .command])

    // Settings window
    static let settingsWidth: CGFloat = 460
    static let settingsHeight: CGFloat = 600
    /// Opacity slider step (5%).
    static let opacityStep: Double = 0.05

    // Power management
    static let wakeAssertionReason = Copy.appName

    // Refresh (seconds)
    /// FSEvents coalescing latency; `AppConstants.ingestDebounce` then bounds how often a refresh starts.
    static let fileEventLatency: TimeInterval = 0.25
    /// Safety net: a full refresh (and a check for newly created source folders) even without file events.
    static let safetyRefreshInterval: TimeInterval = 60
}
