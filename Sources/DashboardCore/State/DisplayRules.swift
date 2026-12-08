import Foundation

/// Pure rules for recognizing the Xeneon Edge and choosing the window mode (spec §6).
public enum DisplayRules {
    /// The Edge: the name contains `XENEON EDGE` (any case), or the screen has exactly 2560×720 pixels.
    public static func isEdge(name: String, pixelWidth: Int, pixelHeight: Int) -> Bool {
        if name.range(of: AppConstants.edgeDisplayName, options: .caseInsensitive) != nil { return true }
        return pixelWidth == AppConstants.edgePixelWidth && pixelHeight == AppConstants.edgePixelHeight
    }

    /// Mode at launch: the Edge by default when connected, unless the saved preference is `.window`.
    public static func initialWindowMode(saved: WindowMode?, isEdgeConnected: Bool) -> WindowMode {
        guard isEdgeConnected else { return .window }
        return saved ?? .edge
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
}
