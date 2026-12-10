import SwiftUI
import DashboardCore

/// Statistics in the detail zone: the 14-day token chart (static) with its legend, under a divider today's total of
/// this Mac ("THIS MAC TODAY", not a quota) and the top projects of today, each over a thin bar of its share in the
/// colour of the provider with most of its tokens. All for the visible providers.
struct StatisticsDetail: View {
    /// Projected (`VisibleProjection`).
    let state: DashboardState
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
            HStack {
                SectionLabel(Copy.statsTitle, scale: scale)
                Spacer(minLength: Theme.Size.labelGap * scale)
                ProviderLegend(providers: state.chartProviders, scale: scale)
            }
            TokenChart(daily: state.daily, scale: scale)
                .frame(maxHeight: .infinity)
            DetailDivider(scale: scale)
            VStack(alignment: .leading, spacing: Theme.Chart.projectGap * scale) {
                today
                ForEach(state.topProjectsToday, id: \.project) { share in
                    ProjectShareRow(share: share, scale: scale)
                }
            }
        }
        .lineLimit(1)
    }

    /// "THIS MAC TODAY 4.1M" … "TOP"
    private var today: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Chart.todayGap * scale) {
            DetailFactLabel(text: Copy.thisMacToday, scale: scale)
            Text(TokenFormatter.compact(state.todayTotal))
                .font(.consoleDisplay(size: Theme.Chart.todayValueFont, scale: scale, weight: .bold))
                .tracking(Theme.tracking(Theme.Chart.todayValueTracking, size: Theme.Chart.todayValueFont, scale: scale))
                .monospacedDigit()
                .foregroundStyle(Theme.Palette.working)
            Spacer(minLength: 0)
            DetailFactLabel(text: Copy.topProjects, scale: scale)
        }
    }
}

/// One of today's top projects: its name and share, then a bar of that share in its top provider's colour (the
/// working colour when unknown).
private struct ProjectShareRow: View {
    let share: ProjectShare
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Chart.projectBarGap * scale) {
            HStack(spacing: Theme.Size.legendGap * scale) {
                Text(share.project)
                    .foregroundStyle(Theme.Palette.textPrimary)
                    .truncationMode(.middle)
                Spacer(minLength: Theme.Size.legendGap * scale)
                Text(PercentFormatter.whole(fraction: share.fraction))
                    .monospacedDigit()
                    .foregroundStyle(Theme.Palette.working)
                    .fixedSize()
            }
            .consoleMono(Theme.Chart.projectFont, tracking: Theme.Chart.projectTracking, scale: scale)
            ShareBar(fraction: share.fraction, color: color, scale: scale)
        }
    }

    private var color: Color { share.topProvider.map(Theme.Palette.provider) ?? Theme.Palette.working }
}

/// A thin rounded track filled to `fraction`.
private struct ShareBar: View {
    let fraction: Double
    let color: Color
    let scale: CGFloat

    var body: some View {
        let height = Theme.Chart.projectBarHeight * scale
        Capsule()
            .fill(Theme.Palette.fieldBox)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(color)
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .overlay { Capsule().strokeBorder(Theme.Palette.borderBase.opacity(Theme.Detail.dividerOpacity), lineWidth: scale) }
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

/// "● CLAUDE  ● CODEX": the providers with tokens in the (projected) chart, so Antigravity gets no entry until it has
/// data (Ruling R4).
private struct ProviderLegend: View {
    let providers: [Provider]
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        HStack(spacing: Theme.Chart.legendItemGap * scale) {
            ForEach(providers, id: \.self) { provider in
                HStack(spacing: Theme.Chart.legendDotGap * scale) {
                    StatusDot(color: Theme.Palette.provider(provider), pulses: false, scale: scale)
                    Text(Copy.providerName(provider))
                }
            }
        }
        .consoleMono(Theme.Chart.legendFont, tracking: Theme.Chart.legendTracking, scale: scale)
        .textCase(.uppercase)
        .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
        .fixedSize()
    }
}
