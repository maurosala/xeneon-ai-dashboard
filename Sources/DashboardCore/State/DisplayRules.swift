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

    /// After a screen change: `.edge` falls back to `.window` when the Edge vanishes and returns when it comes back.
    /// A `.window` the user chose (not displaced) never jumps to the Edge on its own.
    public static func placementAfterScreenChange(_ placement: WindowPlacement, isEdgeConnected: Bool) -> WindowPlacement {
        switch placement.mode {
        case .edge where !isEdgeConnected:
            return WindowPlacement(mode: .window, isDisplacedFromEdge: true)
        case .window where placement.isDisplacedFromEdge && isEdgeConnected:
            return WindowPlacement(mode: .edge)
        default:
            return placement
        }
    }
}
