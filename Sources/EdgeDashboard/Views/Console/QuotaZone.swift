import SwiftUI
import DashboardCore

/// "DISPONIBILITÀ": one card per provider of the projected state (`DashboardState.quotaProviders`), so a hidden
/// provider has no card. The cards scroll when they overflow (`ZoneScroll`). `.horizontal` puts them side by side when
/// they fit (single-column layout). The wide layout (the Edge) passes the compact style, so three cards fit. A card tap
/// filters the session list to its provider (`ProviderFilterChoice`).
struct QuotaZone: View {
    let input: QuotaZoneInput
    let scale: CGFloat
    var axis: Axis = .vertical
    var style = Theme.Quota.regular

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            SectionLabel(Copy.quotaZoneTitle, scale: scale)
            if axis == .horizontal {
                ViewThatFits(in: .horizontal) {
                    cards(HStackLayout(alignment: .top, spacing: style.cardSpacing * scale))
                    cards(VStackLayout(alignment: .leading, spacing: style.cardSpacing * scale))
                }
            } else {
                ZoneScroll {
                    cards(VStackLayout(alignment: .leading, spacing: style.cardSpacing * scale))
                        // Room for the filtering card's outline, which sits outside the card.
                        .padding(Theme.SessionLine.selectionInset * scale)
                }
                .padding(-Theme.SessionLine.selectionInset * scale)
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
                    selected: input.preferences.limit(for: provider), now: input.now, style: style, scale: scale,
                    isFiltering: input.filter.current == provider, onToggleFilter: { input.filter.toggle(provider) }
                ) { kind in input.onSelectLimit(kind, provider) }
            }
        }
    }
}
