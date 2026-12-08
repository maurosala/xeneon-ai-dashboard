import SwiftUI
import DashboardCore

/// Limit gauge ring: a rotating crown of ticks, counter-rotating inner segments, a glowing progress arc on a faint
/// track and the value in the center with its unit ("5H") below; an empty value leaves the unit alone. Mockup
/// geometry (`Theme.Ring`) scaled so the 190-point box becomes `box` points; the frame includes the ticks that
/// reach past the box, so nothing clips. The two rotating layers share one local clock
/// (`HUDTiming.ringFramesPerSecond`); the arc moves only on a value change (event transition).
struct HUDRing: View {
    let fraction: Double
    let value: String
    let unit: String
    let color: Color
    /// Ring box in points, after the layout scale.
    let box: CGFloat
    let scale: CGFloat

    /// Points per mockup point.
    private var factor: CGFloat { box / Theme.Ring.box }

    var body: some View {
        let extent = Theme.Ring.extent * factor
        let ticks = ticks, segments = segments
        ZStack {
            HUDClock(framesPerSecond: HUDTiming.ringFramesPerSecond) { phase in
                ZStack {
                    ticks.rotationEffect(.degrees(phase.tickRotationDegrees))
                    segments.rotationEffect(.degrees(phase.segmentRotationDegrees))
                }
            }
            progress
                .eventAnimation(value: fraction)
            label
        }
        .frame(width: extent, height: extent)
    }

    private var ticks: some View {
        let style = StrokeStyle(lineWidth: Theme.Ring.tickWidth * factor)
        return ZStack {
            RingTicks(long: false).stroke(color.opacity(Theme.Ring.shortTickOpacity), style: style)
            RingTicks(long: true).stroke(color.opacity(Theme.Ring.longTickOpacity), style: style)
        }
    }

    private var segments: some View {
        RingSegments().stroke(color.opacity(Theme.Ring.segmentOpacity), lineWidth: Theme.Ring.segmentWidth * factor)
    }

    private var progress: some View {
        let lineWidth = Theme.Ring.progressWidth * factor
        let diameter = 2 * Theme.Ring.progressRadius * factor
        return ZStack {
            Circle().stroke(color.opacity(Theme.Opacity.track), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(Theme.Ring.startDegrees))
                .shadow(color: color, radius: Theme.Ring.progressGlow * factor)
        }
        .frame(width: diameter, height: diameter)
    }

    private var label: some View {
        VStack(spacing: Theme.Gauge.unitGap * scale) {
            // Sized with the ring (`factor` already includes the layout scale).
            if !value.isEmpty {
                Text(value)
                    .hudDisplay(Theme.FontSize.ringValue, tracking: Theme.Tracking.ringValue, scale: factor)
                    .foregroundStyle(color)
                    .shadow(color: color, radius: Theme.Ring.valueGlow * factor)
            }
            Text(unit)
                .hudMono(Theme.FontSize.ringUnit, tracking: Theme.Tracking.ringUnit, scale: scale)
                .foregroundStyle(Theme.Palette.textMuted)
        }
        .textCase(.uppercase)
        .lineLimit(1)
        .minimumScaleFactor(Theme.Ring.valueMinimumScale)
        .frame(width: 2 * Theme.Ring.segmentRadius * factor)
    }
}
