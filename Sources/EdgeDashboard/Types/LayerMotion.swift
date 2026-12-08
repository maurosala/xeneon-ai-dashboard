import CoreGraphics
import DashboardCore

/// One continuous motion of the HUD (Ruling R10): the `HUDCycle` it replays and how a cycle value becomes the
/// value of a layer property. Shared by the Core Animation layer (live) and the still SwiftUI frame (snapshots).
enum LayerMotion: Equatable {
    /// A ring decoration turning by the cycle's degrees (clockwise when positive, as in SwiftUI).
    case rotation(HUDCycle)
    /// The waiting glow breathing between `Theme.Pulse.restOpacity` and `peakOpacity`.
    case pulse
    /// The ticker strip moving left by whole copies of its text (`copies` of them in the strip).
    case scroll(copies: Int)

    var cycle: HUDCycle {
        switch self {
        case .rotation(let cycle): cycle
        case .pulse: .pulse
        case .scroll: .ticker
        }
    }

    /// The animated layer property.
    var keyPath: String {
        switch self {
        case .rotation: "transform.rotation.z"
        case .pulse: "opacity"
        case .scroll: "transform.translation.x"
        }
    }

    /// The property value for `cycleValue`: radians, opacity, or points along x for a strip `contentWidth` wide.
    func layerValue(_ cycleValue: Double, contentWidth: CGFloat) -> Double {
        switch self {
        case .rotation: cycleValue * .pi / (HUDPhase.fullTurnDegrees / 2)
        case .pulse: Self.opacity(pulse: cycleValue)
        case .scroll(let copies): -cycleValue * Double(contentWidth) / Double(copies)
        }
    }

    static func opacity(pulse: Double) -> Double {
        Theme.Pulse.restOpacity + (Theme.Pulse.peakOpacity - Theme.Pulse.restOpacity) * pulse
    }
}

/// How a motion layer's content is sized: to the host's bounds, or to its natural size (the ticker strip, wider
/// than its viewport), at the host's leading edge and vertically centered.
enum MotionLayerSizing: Equatable {
    case fill
    case natural
}
