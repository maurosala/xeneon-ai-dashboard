import AppKit

/// Window, menu bar, power and refresh settings of the app shell.
enum ShellSettings {
    // Window
    static let windowAutosaveName = "EdgeDashboardWindow"
    static let windowMinSize = CGSize(width: 480, height: 320)
    /// First-launch size in window mode (wide enough for the three-column layout).
    static let windowDefaultSize = CGSize(width: 1440, height: 600)
    static let windowStyle: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
    static let edgeStyle: NSWindow.StyleMask = .borderless
    static let edgeCollectionBehavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary]

    // Preferences (UserDefaults keys)
    static let windowModeKey = "windowMode"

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
