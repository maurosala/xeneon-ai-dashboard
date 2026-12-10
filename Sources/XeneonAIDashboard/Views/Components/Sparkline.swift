import SwiftUI

/// A polyline over the full width, one point per value, on a scale from 0 to the largest value (at least 1). A `nil`
/// breaks the line. With no value, or only `nil`, just a flat baseline.
struct Sparkline: View {
    let values: [Double?]
    let color: Color
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            let lineWidth = Theme.Component.sparklineLineWidth * scale
            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: size.height))
            baseline.addLine(to: CGPoint(x: size.width, y: size.height))
            context.stroke(
                baseline, with: .color(color.opacity(Theme.Component.sparklineBaselineOpacity)), lineWidth: lineWidth
            )
            context.stroke(
                Self.path(values, in: size, inset: lineWidth / 2), with: .color(color),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            )
        }
        .accessibilityHidden(true)
    }

    /// The line, one sub-path per run of values; a lone value is a dot.
    static func path(_ values: [Double?], in size: CGSize, inset: CGFloat = 0) -> Path {
        let top = max(values.compactMap { $0 }.max() ?? 0, Theme.Component.sparklineMinimumMax)
        let height = max(size.height - 2 * inset, 0)
        let step = values.count > 1 ? size.width / CGFloat(values.count - 1) : 0
        var path = Path()
        var isDrawing = false
        for (index, value) in values.enumerated() {
            guard let value else {
                isDrawing = false
                continue
            }
            let point = CGPoint(
                x: values.count > 1 ? step * CGFloat(index) : size.width / 2,
                y: size.height - inset - height * CGFloat(max(value, 0) / top)
            )
            if isDrawing {
                path.addLine(to: point)
            } else {
                path.move(to: point)
                path.addLine(to: point)
                isDrawing = true
            }
        }
        return path
    }
}
