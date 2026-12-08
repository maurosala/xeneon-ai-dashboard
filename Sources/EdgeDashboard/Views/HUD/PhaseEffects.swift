import SwiftUI
import DashboardCore

// The only column views that read `\.hudPhase`: each is a thin wrapper around a static layer, so a frame
// re-evaluates just these wrappers and the static content inside them is left alone.

/// Rotates `content` by an angle of the phase (the ring's tick crown or inner segments).
struct PhaseRotation<Content: View>: View {
    let degrees: KeyPath<HUDPhase, Double>
    let content: Content
    @Environment(\.hudPhase) private var phase

    init(_ degrees: KeyPath<HUDPhase, Double>, @ViewBuilder content: () -> Content) {
        self.degrees = degrees
        self.content = content()
    }

    var body: some View {
        content.rotationEffect(.degrees(phase[keyPath: degrees]))
    }
}

extension View {
    /// The amber breathing glow of a request row behind the view, when `isOn`. The one entry point of the pulse, so
    /// its clock can move (local `TimelineView`, Task 8) without touching the rows.
    func waitingPulse(_ isOn: Bool, scale: CGFloat) -> some View {
        background { if isOn { WaitingPulse(scale: scale) } }
    }
}

/// Breathing warm glow of a waiting row, outside and inside its border. Radii and colors are fixed, so the blurred
/// layers are rendered once; only the stack's opacity follows `phase.pulse`, which just re-composites them.
struct WaitingPulse: View {
    let scale: CGFloat
    @Environment(\.hudPhase) private var phase

    var body: some View {
        let pulse = phase.pulse
        ZStack {
            Rectangle()
                .stroke(Theme.Palette.hotPulse.opacity(Theme.Pulse.outerOpacity), lineWidth: Theme.Pulse.outerWidth * scale)
                .blur(radius: Theme.Pulse.outerRadius * scale)
            Rectangle()
                .strokeBorder(Theme.Palette.hotPulse.opacity(Theme.Pulse.innerOpacity), lineWidth: Theme.Pulse.outerWidth * scale)
                .blur(radius: Theme.Pulse.innerRadius * scale)
                .clipShape(Rectangle())
        }
        .opacity(Theme.Pulse.restOpacity + (Theme.Pulse.peakOpacity - Theme.Pulse.restOpacity) * pulse)
        .allowsHitTesting(false)
    }
}

/// The chart's vertical beam, going left to right and back with `phase.sweepFraction`. Hidden at rest: a beam
/// frozen at the left edge would read as an axis.
struct ChartSweep: View {
    let scale: CGFloat
    @Environment(\.hudPhase) private var phase

    var body: some View {
        if !phase.isAtRest {
            GeometryReader { proxy in
                let width = Theme.Chart.sweepWidth * scale
                let halo = Theme.Chart.sweepHalo * scale
                ZStack {
                    Rectangle()
                        .fill(Theme.Palette.sweep.opacity(Theme.Opacity.sweepGlow))
                        .frame(width: width + 2 * halo)
                        .blur(radius: Theme.Chart.sweepGlow * scale)
                    Rectangle().fill(Theme.Palette.sweep).frame(width: width)
                }
                .frame(width: width)
                .opacity(Theme.Opacity.sweep)
                .offset(x: (proxy.size.width - width) * phase.sweepFraction)
            }
            .allowsHitTesting(false)
        }
    }
}
