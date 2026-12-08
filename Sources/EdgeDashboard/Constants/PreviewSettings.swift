import CoreGraphics

/// Debug command `EdgeDashboard --render-preview <dir>`: PNG snapshots of the dashboard.
enum PreviewSettings {
    static let argument = "--render-preview"
    static let filePrefix = "dashboard-"
    static let fileExtension = "png"
    static let unavailableSuffix = "-unavailable"
    /// Pixel density of the PNGs (2 = Retina).
    static let displayScale: CGFloat = 2
    static let sizes: [CGSize] = [
        CGSize(width: 2560, height: 720),
        CGSize(width: 1280, height: 360),
        CGSize(width: 1440, height: 900),
        CGSize(width: 600, height: 900),
        ShellSettings.windowMinContentSize,
    ]
    /// Size used for the extra snapshot with unavailable / reset limits.
    static let unavailableSize = CGSize(width: 2560, height: 720)
}
