import SwiftUI
import DashboardCore

/// "DISPONIBILITÀ": one compact card per provider of the projected state (`DashboardState.quotaProviders`), so a
/// hidden provider has no card. The cards scroll when they overflow (`ZoneScroll`). `.horizontal` puts them side by
/// side when they fit (single-column layout).
struct QuotaZone: View {
    let input: QuotaZoneInput
    let scale: CGFloat
    var axis: Axis = .vertical

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            SectionLabel(Copy.quotaZoneTitle, scale: scale)
            if axis == .horizontal {
                ViewThatFits(in: .horizontal) {
                    cards(HStackLayout(alignment: .top, spacing: Theme.Quota.cardSpacing * scale))
                    cards(VStackLayout(alignment: .leading, spacing: Theme.Quota.cardSpacing * scale))
                }
            } else {
                ZoneScroll {
                    cards(VStackLayout(alignment: .leading, spacing: Theme.Quota.cardSpacing * scale))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cards(_ layout: some Layout) -> some View {
        layout {
            ForEach(input.state.quotaProviders, id: \.self) { provider in
                QuotaCard(
                    provider: provider, display: input.state.limits[provider],
                    integration: input.state.integrations[provider],
                    selected: input.preferences.limit(for: provider), now: input.now, scale: scale
                ) { kind in input.onSelectLimit(kind, provider) }
            }
        }
    }
}
