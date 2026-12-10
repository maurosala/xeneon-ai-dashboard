import SwiftUI
import DashboardCore

extension View {
    /// The amber breathing glow of a request row behind the view, when `isOn`.
    func waitingPulse(_ isOn: Bool, scale: CGFloat) -> some View {
        background { if isOn { WaitingPulse(scale: scale) } }
    }
}

/// Breathing soft glow along the border of a waiting card: rendered once into a layer whose opacity Core Animation
/// breathes (`MotionLayer`, `LayerMotion.pulse`). The layer reaches `Theme.Pulse.bleed` past the card, where the glow
/// spills; the pulse of the row's dot goes with it.
struct WaitingPulse: View {
    let scale: CGFloat

    var body: some View {
        MotionLayer(motion: .pulse, bleed: Theme.Pulse.bleed * scale, key: scale) { PulseGlow(scale: scale) }
            .allowsHitTesting(false)
    }
}

/// The amber glow along a request card's border, at full strength. Radii and colours are fixed, so the blur is
/// rendered once.
struct PulseGlow: View {
    let scale: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.Component.cardRadius * scale, style: .continuous)
            .stroke(Theme.Palette.hotPulse.opacity(Theme.Pulse.outerOpacity), lineWidth: Theme.Pulse.outerWidth * scale)
            .blur(radius: Theme.Pulse.outerRadius * scale)
    }
}
