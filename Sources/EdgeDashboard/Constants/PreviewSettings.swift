import AppKit
import DashboardCore

/// Debug command `EdgeDashboard --render-preview <dir>`: JPEG snapshots of the dashboard (the docs screenshots).
enum PreviewSettings {
    static let argument = "--render-preview"
    static let filePrefix = "dashboard-"
    /// JPEG, not PNG: the textured HUD background (grid, scanlines, glows) compresses poorly as PNG (about 1,8 MB
    /// per 2560×720 frame even at 1×), so the docs screenshots would bloat the repository.
    static let fileType: NSBitmapImageRep.FileType = .jpeg
    static let fileExtension = "jpg"
    /// High quality: no visible artifacts on the thin HUD lines.
    static let jpegQuality = 0.9
    static let unavailableSuffix = "-unavailable"
    /// Pixel density of the snapshots: 1 pixel per point keeps the docs screenshots small.
    static let displayScale: CGFloat = 1
    static let sizes: [CGSize] = [
        CGSize(width: 2560, height: 720),
        CGSize(width: 1280, height: 360),
        CGSize(width: 1440, height: 900),
        CGSize(width: 600, height: 900),
        ShellSettings.windowMinContentSize,
    ]
    /// Size used for the extra snapshot with unavailable / reset limits.
    static let unavailableSize = CGSize(width: 2560, height: 720)
    /// Extra snapshot at the peak of the waiting pulse (half of `HUDTiming.pulsePeriod`); every other snapshot is
    /// the still frame (phase 0).
    static let pulsePhase = HUDPhase(elapsed: HUDTiming.pulsePeriod / 2)
    static let pulseSize = CGSize(width: 2560, height: 720)
    static let pulseSuffix = "-pulse"
}
