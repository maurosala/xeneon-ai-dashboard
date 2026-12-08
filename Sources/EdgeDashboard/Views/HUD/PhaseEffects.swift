import SwiftUI
import DashboardCore

extension View {
    /// The amber breathing glow of a request row behind the view, when `isOn`.
    func waitingPulse(_ isOn: Bool, scale: CGFloat) -> some View {
        background { if isOn { WaitingPulse(scale: scale) } }
    }
}

/// Breathing warm glow of a waiting row, on its own clock. The blurred layers are built once; each frame only
/// changes the stack's opacity (`phase.pulse`), which just re-composites them.
struct WaitingPulse: View {
    let scale: CGFloat

    var body: some View {
        let glow = PulseGlow(scale: scale)
        HUDClock { phase in
            glow.opacity(Theme.Pulse.restOpacity + (Theme.Pulse.peakOpacity - Theme.Pulse.restOpacity) * phase.pulse)
        }
        .allowsHitTesting(false)
    }
}

/// The warm glow of a request row, outside and inside its border, at full strength. Radii and colors are fixed, so
/// the blur is rendered once.
struct PulseGlow: View {
    let scale: CGFloat

    var body: some View {
        ZStack {
            Rectangle()
                .stroke(Theme.Palette.hotPulse.opacity(Theme.Pulse.outerOpacity), lineWidth: Theme.Pulse.outerWidth * scale)
                .blur(radius: Theme.Pulse.outerRadius * scale)
            Rectangle()
                .strokeBorder(Theme.Palette.hotPulse.opacity(Theme.Pulse.innerOpacity), lineWidth: Theme.Pulse.outerWidth * scale)
                .blur(radius: Theme.Pulse.innerRadius * scale)
                .clipShape(Rectangle())
        }
    }
}
