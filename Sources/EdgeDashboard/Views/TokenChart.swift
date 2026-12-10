import SwiftUI
import DashboardCore

/// Daily token bars, oldest day first, in a dark rounded box: Claude at the bottom, Codex on top, each a vertical
/// gradient of its provider colour (25 % at the bottom to 100 % at the top), today's bar outlined, faint horizontal
/// guides and a baseline; "-13D" under the first day and "TODAY" under the last. Static: it changes only with the
/// data.
struct TokenChart: View {
    let daily: [DailyTokens]
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let heights = TokenChartScale.heights(for: daily)
        let shape = RoundedRectangle(cornerRadius: Theme.Chart.boxRadius * scale, style: .continuous)
        VStack(spacing: Theme.Chart.dayLabelGap * scale) {
            plot(heights)
            dayLabels(count: heights.count)
        }
        .padding(Theme.Chart.boxPadding * scale)
        .background { shape.fill(Theme.Palette.fieldBox.opacity(Theme.Chart.boxFillOpacity)) }
        .overlay {
            shape.strokeBorder(
                Theme.Palette.borderBase.opacity(
                    increaseContrast ? Theme.Component.highContrastBorderOpacity : Theme.Chart.boxBorderOpacity
                ),
                lineWidth: Theme.Component.cardBorderWidth * scale
            )
        }
    }

    private func plot(_ heights: [TokenBarHeights]) -> some View {
        GeometryReader { proxy in
            let barArea = proxy.size.height * Theme.Chart.maxBarFraction
            HStack(alignment: .bottom, spacing: Theme.Chart.barGap * scale) {
                ForEach(heights.indices, id: \.self) { index in
                    TokenBar(heights: heights[index], isToday: index == heights.count - 1, maxHeight: barArea, scale: scale)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottom)
        }
        .background {
            HorizontalGuides(spacing: Theme.Chart.guideSpacing * scale)
                .stroke(Theme.Palette.chartGuide, lineWidth: Theme.Chart.lineWidth * scale)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.Palette.chartBaseline).frame(height: Theme.Chart.lineWidth * scale)
        }
    }

    /// "-13D" at the first day's left edge, "TODAY" at the last day's right edge.
    private func dayLabels(count: Int) -> some View {
        HStack {
            if count > 1 {
                Text(Copy.chartStart(days: count))
                    .consoleMono(Theme.Chart.dayFont, tracking: Theme.Chart.dayTracking, scale: scale)
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
            }
            Spacer(minLength: 0)
            Text(Copy.today)
                .consoleMono(Theme.Chart.dayFont, tracking: Theme.Chart.dayTracking, scale: scale, weight: .bold)
                .foregroundStyle(Theme.Palette.working)
        }
        .textCase(.uppercase)
        .lineLimit(1)
    }
}

/// One day: a gradient bar per provider, Codex stacked on Claude with a small gap; today's outlined.
private struct TokenBar: View {
    let heights: TokenBarHeights
    let isToday: Bool
    let maxHeight: CGFloat
    let scale: CGFloat

    var body: some View {
        VStack(spacing: Theme.Chart.codexGap * scale) {
            if heights.codex > 0 { segment(heights.codex, color: Theme.Palette.codex) }
            if heights.claude > 0 { segment(heights.claude, color: Theme.Palette.claude) }
        }
    }

    private func segment(_ fraction: Double, color: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Chart.barRadius * scale, style: .continuous)
        return shape
            .fill(LinearGradient(
                colors: [color.opacity(Theme.Chart.barTopOpacity), color.opacity(Theme.Chart.barBottomOpacity)],
                startPoint: .top, endPoint: .bottom
            ))
            .overlay {
                if isToday {
                    shape.strokeBorder(Theme.Palette.textPrimary, lineWidth: Theme.Chart.todayOutlineWidth * scale)
                }
            }
            .frame(height: maxHeight * fraction)
    }
}
