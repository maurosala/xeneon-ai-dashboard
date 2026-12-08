import SwiftUI
import Charts
import DashboardCore

/// Token statistics: stacked bars for the last 14 days, today's total and top projects.
struct StatsColumn: View {
    let state: DashboardState
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            HStack {
                SectionLabel(Copy.statsTitle, scale: scale)
                Spacer(minLength: Theme.Size.labelGap * scale)
                ProviderLegend(scale: scale)
            }
            TokenBars(daily: state.daily)
                .frame(maxHeight: .infinity)
            HStack(alignment: .firstTextBaseline, spacing: Theme.Size.legendGap * scale) {
                Text(Copy.today).foregroundStyle(Theme.Palette.textMuted)
                Text(TokenFormatter.compact(state.todayTotal))
                    .font(.dashboard(Theme.FontSize.todayValue, scale: scale, weight: .bold))
                    .foregroundStyle(Theme.Palette.textPrimary)
                Text(Copy.topProjects).foregroundStyle(Theme.Palette.textMuted)
            }
            VStack(alignment: .leading, spacing: Theme.Size.textLineGap * scale) {
                ForEach(state.topProjectsToday, id: \.project) { share in
                    HStack {
                        Text(share.project).foregroundStyle(Theme.Palette.textPrimary)
                        Spacer(minLength: Theme.Size.legendGap * scale)
                        Text(PercentFormatter.whole(fraction: share.fraction))
                            .foregroundStyle(Theme.Palette.textMuted)
                            .monospacedDigit()
                    }
                }
            }
        }
        .font(.dashboard(Theme.FontSize.body, scale: scale))
        .lineLimit(1)
    }
}

private struct TokenBars: View {
    let daily: [DailyTokens]

    var body: some View {
        Chart {
            ForEach(daily, id: \.day) { entry in
                ForEach(Provider.allCases, id: \.self) { provider in
                    BarMark(
                        x: .value(Copy.chartDayAxis, entry.day, unit: .day),
                        y: .value(Copy.chartTokensAxis, entry.byProvider[provider] ?? 0)
                    )
                    .foregroundStyle(Theme.Palette.provider(provider))
                }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
    }
}

private struct ProviderLegend: View {
    let scale: CGFloat

    var body: some View {
        HStack(spacing: Theme.Size.rowItemGap * scale) {
            ForEach(Provider.allCases, id: \.self) { provider in
                HStack(spacing: Theme.Size.legendGap * scale) {
                    Circle()
                        .fill(Theme.Palette.provider(provider))
                        .frame(width: Theme.Size.legendDot * scale, height: Theme.Size.legendDot * scale)
                    Text(Copy.providerName(provider)).foregroundStyle(Theme.Palette.textMuted)
                }
            }
        }
        .font(.dashboard(Theme.FontSize.label, scale: scale))
        .fixedSize()
    }
}
