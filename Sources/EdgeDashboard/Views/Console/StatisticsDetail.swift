import SwiftUI
import DashboardCore

/// Statistics in the detail zone: the 14-day token chart (no sweep: the beam went with the old chart column), its
/// legend, today's total and the top projects of today, all for the visible providers.
struct StatisticsDetail: View {
    /// Projected (`VisibleProjection`).
    let state: DashboardState
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            HStack {
                SectionLabel(Copy.statsTitle, scale: scale)
                Spacer(minLength: Theme.Size.labelGap * scale)
                ProviderLegend(providers: state.chartProviders, scale: scale)
            }
            TokenChart(daily: state.daily, showsSweep: false, scale: scale)
                .frame(maxHeight: .infinity)
            VStack(alignment: .leading, spacing: Theme.Chart.topRowGap * scale) {
                today
                ForEach(state.topProjectsToday, id: \.project) { share in
                    HStack {
                        Text(share.project)
                            .hudDisplay(Theme.FontSize.topProject, tracking: Theme.Tracking.topProject, scale: scale)
                            .foregroundStyle(Theme.Palette.textPrimary)
                        Spacer(minLength: Theme.Size.legendGap * scale)
                        Text(PercentFormatter.whole(fraction: share.fraction))
                            .hudMono(Theme.FontSize.topProject, tracking: Theme.Tracking.topProject, scale: scale)
                            .foregroundStyle(Theme.Palette.label)
                    }
                }
            }
        }
        .lineLimit(1)
    }

    /// "OGGI 4,1M TOP"
    private var today: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Chart.todayGap * scale) {
            Text(Copy.today)
            Text(TokenFormatter.compact(state.todayTotal))
                .hudDisplay(Theme.FontSize.todayValue, tracking: Theme.Tracking.todayValue, scale: scale)
                .foregroundStyle(Theme.Palette.ice)
                .shadow(color: Theme.Palette.labelGlow, radius: Theme.Chart.todayValueGlow * scale)
            Text(Copy.topProjects)
        }
        .hudMono(Theme.FontSize.todayLabel, tracking: Theme.Tracking.todayLabel, scale: scale)
        .textCase(.uppercase)
        .foregroundStyle(Theme.Palette.textMuted)
    }
}

/// "◆ CLAUDE  ◆ CODEX": the providers with tokens in the (projected) chart, so Antigravity gets no entry until it has
/// data (Ruling R4).
private struct ProviderLegend: View {
    let providers: [Provider]
    let scale: CGFloat

    var body: some View {
        HStack(spacing: Theme.Chart.legendItemGap * scale) {
            ForEach(providers, id: \.self) { provider in
                HStack(spacing: Theme.Chart.legendDiamondGap * scale) {
                    Diamond()
                        .fill(Theme.Palette.provider(provider))
                        .frame(width: Theme.Chart.legendDiamond * scale, height: Theme.Chart.legendDiamond * scale)
                    Text(Copy.providerName(provider))
                }
            }
        }
        .hudMono(Theme.FontSize.legend, tracking: Theme.Tracking.legend, scale: scale)
        .textCase(.uppercase)
        .foregroundStyle(Theme.Palette.textMuted)
        .fixedSize()
    }
}
