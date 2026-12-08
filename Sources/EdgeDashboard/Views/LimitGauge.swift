import SwiftUI
import DashboardCore

/// One provider's limits: the 5h ring, then the name, the reset time and the segmented weekly bar.
struct LimitGauge: View {
    let provider: Provider
    let display: ProviderLimitDisplay
    let now: Date
    let metrics: GaugeMetrics
    let scale: CGFloat

    private var color: Color { Theme.Palette.provider(provider) }

    var body: some View {
        HStack(spacing: metrics.ringTextGap * scale) {
            HUDRing(
                fraction: display.fiveHour.fillFraction, value: LimitText.value(display.fiveHour),
                unit: Copy.fiveHourWindow, color: color, box: metrics.ringBox * scale, scale: scale
            )
            info
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Copy.providerName(provider))
                .hudDisplay(Theme.FontSize.gaugeName, tracking: Theme.Tracking.gaugeName, scale: scale)
                .foregroundStyle(color)
            Text(LimitText.fiveHourMeta(display.fiveHour, now: now))
                .hudMono(Theme.FontSize.gaugeMeta, tracking: Theme.Tracking.gaugeMeta, scale: scale)
                .padding(.top, Theme.Gauge.nameGap * scale)
                .padding(.bottom, Theme.Gauge.metaGap * scale)
            week
            if let note = LimitText.weeklyNote(display.weekly) {
                Text(note)
                    .hudMono(Theme.FontSize.gaugeWeek, tracking: Theme.Tracking.gaugeWeek, scale: scale)
                    .padding(.top, Theme.Size.textLineGap * scale)
            }
        }
        .foregroundStyle(Theme.Palette.textMuted)
        .textCase(.uppercase)
        .lineLimit(1)
        .fixedSize()
    }

    /// "7G ▮▮▮▯▯▯ 34%"
    private var week: some View {
        HStack(spacing: Theme.Gauge.weekItemGap * scale) {
            Text(Copy.weekWindow)
            SegmentedBar(
                fraction: display.weekly.fillFraction, color: color, width: metrics.weekBarWidth * scale, scale: scale
            )
            Text(LimitText.value(display.weekly))
        }
        .hudMono(Theme.FontSize.gaugeWeek, tracking: Theme.Tracking.gaugeWeek, scale: scale)
    }
}
