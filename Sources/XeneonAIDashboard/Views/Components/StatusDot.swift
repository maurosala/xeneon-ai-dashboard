import SwiftUI

/// A glowing status dot. With `pulses` it breathes on a `MotionLayer` (`LayerMotion.pulse`), except where event
/// motion is stopped (`\.stopsMotion`: Still, Reduce Motion).
struct StatusDot: View {
    let color: Color
    let pulses: Bool
    let scale: CGFloat
    @Environment(\.stopsMotion) private var stopsMotion

    var body: some View {
        let glow = Theme.Component.dotGlow * scale
        let diameter = Theme.Component.dotDiameter * scale
        Group {
            if pulses, !stopsMotion {
                MotionLayer(motion: .pulse, bleed: glow, key: Key(color: color, scale: scale)) { dot }
            } else {
                dot
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
    }

    private var dot: some View {
        Circle()
            .fill(color)
            .frame(width: Theme.Component.dotDiameter * scale, height: Theme.Component.dotDiameter * scale)
            .shadow(color: color.opacity(Theme.Component.dotGlowOpacity), radius: Theme.Component.dotGlow * scale)
    }

    /// What the layer's content depends on.
    private struct Key: Hashable {
        let color: Color
        let scale: CGFloat
    }
}
