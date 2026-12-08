import SwiftUI

/// The weekly bar of a limit gauge: a row of small blocks, faint cyan when empty, lit in `color` with a glow up to
/// `fraction` of the width.
struct SegmentedBar: View {
    let fraction: Double
    let color: Color
    /// Bar width in points, after the layout scale.
    let width: CGFloat
    let scale: CGFloat

    var body: some View {
        let segments = BarSegments(segment: Theme.Gauge.weekSegment * scale, gap: Theme.Gauge.weekSegmentGap * scale)
        ZStack(alignment: .leading) {
            segments.fill(Theme.Palette.weekTrack)
            segments.fill(color)
                .mask(alignment: .leading) { Rectangle().frame(width: width * fraction) }
                .shadow(color: color, radius: Theme.Gauge.weekGlow * scale)
        }
        .frame(width: width, height: Theme.Gauge.weekBarHeight * scale)
    }
}
