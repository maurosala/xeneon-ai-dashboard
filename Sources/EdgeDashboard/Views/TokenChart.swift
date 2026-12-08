import SwiftUI
import DashboardCore

/// Daily token bars, oldest day first: Claude at the bottom, Codex on top, today's bar lighter with "OGGI" under
/// it, faint horizontal guides, a baseline and, when `showsSweep`, the moving beam.
struct TokenChart: View {
    let daily: [DailyTokens]
    let showsSweep: Bool
    let scale: CGFloat

    var body: some View {
        let heights = TokenChartScale.heights(for: daily)
        VStack(spacing: 0) {
            plot(heights)
            dayLabels(count: heights.count)
        }
    }

    private func plot(_ heights: [TokenBarHeights]) -> some View {
        GeometryReader { proxy in
            let barArea = proxy.size.height * Theme.Chart.maxBarFraction
            columns(count: heights.count, alignment: .bottom) { index in
                TokenBar(heights: heights[index], isToday: index == heights.count - 1, maxHeight: barArea, scale: scale)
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
        .overlay { if showsSweep { ChartSweep(scale: scale) } }
    }

    /// Same columns as the bars, with "OGGI" centered under the last one.
    private func dayLabels(count: Int) -> some View {
        columns(count: count, alignment: .center) { index in
            Color.clear.overlay {
                if index == count - 1 {
                    Text(Copy.today)
                        .hudMono(Theme.FontSize.chartDay, tracking: Theme.Tracking.chartDay, scale: scale)
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.Palette.label)
                        .fixedSize()
                }
            }
        }
        .frame(height: Theme.Chart.dayLabelHeight * scale)
    }

    private func columns<Column: View>(
        count: Int, alignment: VerticalAlignment, @ViewBuilder column: @escaping (Int) -> Column
    ) -> some View {
        HStack(alignment: alignment, spacing: Theme.Chart.barGap * scale) {
            ForEach(0..<count, id: \.self) { index in
                column(index).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Theme.Chart.sideInset * scale)
    }
}

/// One day: a glowing gradient bar per provider, Codex stacked on Claude with a small gap.
private struct TokenBar: View {
    let heights: TokenBarHeights
    let isToday: Bool
    let maxHeight: CGFloat
    let scale: CGFloat

    var body: some View {
        VStack(spacing: Theme.Chart.codexGap * scale) {
            if heights.codex > 0 {
                segment(
                    heights.codex, color: Theme.Palette.codex,
                    top: Theme.Palette.codex.opacity(Theme.Opacity.codexBarTop),
                    bottom: Theme.Palette.codex.opacity(Theme.Opacity.codexBarBottom)
                )
            }
            segment(
                heights.claude, color: Theme.Palette.claude,
                top: isToday ? Theme.Palette.todayBarTop : Theme.Palette.claude.opacity(Theme.Opacity.claudeBarTop),
                bottom: Theme.Palette.claude.opacity(isToday ? Theme.Opacity.todayBarBottom : Theme.Opacity.claudeBarBottom)
            )
        }
    }

    private func segment(_ fraction: Double, color: Color, top: Color, bottom: Color) -> some View {
        Rectangle()
            .fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
            .frame(height: maxHeight * fraction)
            .shadow(color: color.opacity(Theme.Opacity.barGlow), radius: Theme.Chart.barGlow * scale)
    }
}
