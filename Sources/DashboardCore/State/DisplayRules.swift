import Foundation

/// Pure rules for recognizing the Xeneon Edge and choosing the window mode (spec §6).
public enum DisplayRules {
    /// The Edge: the name contains `XENEON EDGE` (any case), or the screen has exactly 2560×720 pixels.
    public static func isEdge(name: String, pixelWidth: Int, pixelHeight: Int) -> Bool {
        if name.range(of: AppConstants.edgeDisplayName, options: .caseInsensitive) != nil { return true }
        return pixelWidth == AppConstants.edgePixelWidth && pixelHeight == AppConstants.edgePixelHeight
    }

    /// Mode at launch: the saved preference, the Edge when none is saved; a preferred Edge that is not connected
    /// starts as `.window`. Standard and Floating need no particular screen.
    public static func initialWindowMode(saved: WindowMode?, isEdgeConnected: Bool) -> WindowMode {
        let preferred = saved ?? .edge
        return preferred == .edge && !isEdgeConnected ? .window : preferred
    }

    /// Placement at launch. Without the Edge, a preference for it (saved `.edge`, or none: the Edge is the default)
    /// starts as a window that still waits for the Edge during the launch grace period (Ruling R13).
    public static func initialPlacement(saved: WindowMode?, isEdgeConnected: Bool) -> WindowPlacement {
        let mode = initialWindowMode(saved: saved, isEdgeConnected: isEdgeConnected)
        let prefersEdge = (saved ?? .edge) == .edge
        return WindowPlacement(mode: mode, isAwaitingEdgeAtLaunch: mode == .window && prefersEdge)
    }

    /// After a screen change: `.edge` falls back to `.window` when the Edge vanishes and returns when it comes back.
    /// A window waiting for the Edge since launch moves to it only within `AppConstants.launchEdgeGracePeriod` of
    /// launch (Ruling R13). Otherwise a `.window` never jumps to the Edge on its own (spec §6).
    public static func placementAfterScreenChange(
        _ placement: WindowPlacement, isEdgeConnected: Bool, timeSinceLaunch: TimeInterval = .infinity
    ) -> WindowPlacement {
        switch placement.mode {
        case .edge where !isEdgeConnected:
            return WindowPlacement(mode: .window, isDisplacedFromEdge: true)
        case .window where isEdgeConnected && placement.isDisplacedFromEdge:
            return WindowPlacement(mode: .edge)
        case .window where isEdgeConnected && placement.isAwaitingEdgeAtLaunch
            && timeSinceLaunch <= AppConstants.launchEdgeGracePeriod:
            return WindowPlacement(mode: .edge)
        default:
            return placement
        }
    }

    /// Full screen starts from Standard or Floating; the Edge strip never goes full screen.
    public static func allowsFullScreen(_ mode: WindowMode) -> Bool {
        mode != .edge
    }

    /// Whether a mode can be chosen now (menu, settings, top bar): the Edge needs its screen; the others always can.
    public static func isSelectable(_ mode: WindowMode, isEdgeConnected: Bool) -> Bool {
        mode != .edge || isEdgeConnected
    }

    /// Floating keeps the window above the others, except while full screen (restored on exit).
    public static func floatsAboveOthers(_ mode: WindowMode, isFullScreen: Bool) -> Bool {
        mode == .floating && !isFullScreen
    }
}
