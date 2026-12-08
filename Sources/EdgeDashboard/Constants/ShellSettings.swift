import AppKit

/// Window, menu bar, power and refresh settings of the app shell.
enum ShellSettings {
    // Window
    static let windowAutosaveName = "EdgeDashboardWindow"
    /// Smallest content in window mode: the single-column layout fits unclipped (limits side by side, one working
    /// row, statistics). Checked with `--render-preview`, which also renders this size.
    static let windowMinContentSize = CGSize(width: 500, height: 600)
    /// First-launch size in window mode (wide enough for the three-column layout).
    static let windowDefaultSize = CGSize(width: 1440, height: 600)
    static let windowStyle: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
    static let edgeStyle: NSWindow.StyleMask = .borderless
    static let edgeCollectionBehavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary]
    /// Above the menu bar: with "Displays have separate Spaces" every screen has its own menu bar, which would
    /// otherwise hide the top of the Edge strip. The frame is confined to the Edge, so other screens are unaffected.
    static let edgeWindowLevel: NSWindow.Level = .statusBar
    static let windowLevel: NSWindow.Level = .normal

    // Preferences (UserDefaults keys)
    static let windowModeKey = "windowMode"
    static let anthropicLimitsKey = "readAnthropicLimits"
    /// 24 h local time, whatever the system locale.
    static let updateTimeFormat = "HH:mm"

    // Menu bar
    static let menuBarSymbol = "gauge.with.dots.needle.33percent"

    // Power management
    static let wakeAssertionReason = Copy.appName

    // Refresh (seconds)
    /// FSEvents coalescing latency; `AppConstants.ingestDebounce` then bounds how often a refresh starts.
    static let fileEventLatency: TimeInterval = 0.25
    /// Safety net: a full refresh (and a check for newly created source folders) even without file events.
    static let safetyRefreshInterval: TimeInterval = 60
}
