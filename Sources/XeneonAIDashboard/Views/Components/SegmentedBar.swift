import SwiftUI

/// A quota window as `Theme.Quota.segmentCount` rounded segments, lit in `color` for the remaining share (rounded to
/// whole segments), the rest a faint track. `width` fixes the bar's width (group rows, so their bars line up); `nil`
/// lets it take the width its row leaves.
struct SegmentedBar: View {
    let fraction: Double
    let color: Color
    var width: CGFloat?
    let scale: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Quota.segmentRadius * scale, style: .continuous)
        HStack(spacing: Theme.Quota.segmentGap * scale) {
            ForEach(0..<Theme.Quota.segmentCount, id: \.self) { index in
                shape.fill(index < litSegments ? color : Theme.Palette.borderBase.opacity(Theme.Quota.segmentTrackOpacity))
            }
        }
        .frame(width: width, height: Theme.Quota.segmentHeight * scale)
        .frame(maxWidth: width == nil ? .infinity : nil)
    }

    private var litSegments: Int {
        Int((min(max(fraction, 0), 1) * Double(Theme.Quota.segmentCount)).rounded())
    }
}
