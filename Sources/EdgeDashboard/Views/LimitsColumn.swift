import SwiftUI
import DashboardCore

/// Subscription limits: one HUD gauge per provider. The gauges shrink to `Theme.Gauge.compact` when the regular
/// ones do not fit the width, so a ring never clips.
struct LimitsColumn: View {
    let limits: [Provider: ProviderLimitDisplay]
    let now: Date
    let scale: CGFloat
    /// `.horizontal` places providers side by side when they fit, stacked otherwise (single-column layout).
    var axis: Axis = .vertical

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            SectionLabel(Copy.limitsTitle, scale: scale)
            ViewThatFits(in: .horizontal) {
                if axis == .horizontal {
                    gauges(.horizontal, Theme.Gauge.regular)
                    gauges(.horizontal, Theme.Gauge.compact)
                } else {
                    gauges(.vertical, Theme.Gauge.regular)
                }
                gauges(.vertical, Theme.Gauge.compact)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func gauges(_ axis: Axis, _ metrics: GaugeMetrics) -> some View {
        let layout = axis == .vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Gauge.spacing * scale))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Size.sectionGap * scale))
        return layout {
            ForEach(Provider.allCases, id: \.self) { provider in
                if let display = limits[provider] {
                    LimitGauge(provider: provider, display: display, now: now, metrics: metrics, scale: scale)
                }
            }
        }
    }
}
