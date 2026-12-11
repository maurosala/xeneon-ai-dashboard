import SwiftUI
import DashboardCore

/// "ACCOUNT QUOTA": one card per provider of the projected state (`DashboardState.quotaProviders`), so a hidden
/// provider has no card. In the wide and medium layouts the cards share a locked height (`QuotaColumnLayout`); when
/// their minimums do not fit the column they scroll instead (`ZoneScroll`). `.horizontal` (single-column layout) keeps
/// their natural heights and puts them side by side when they fit. A card tap filters the session list to its
/// provider (`ProviderFilterChoice`). ⇄ at the right end of the heading switches every card's ring between 5H and 7D.
struct QuotaZone: View {
    let input: QuotaZoneInput
    let scale: CGFloat
    var axis: Axis = .vertical

    @Environment(\.windowContentHeight) private var windowHeight

    var body: some View {
        let spacing = Theme.Quota.cardSpacing * scale
        // Room for the filtering card's glow, which reaches outside the card.
        let inset = Theme.SessionLine.selectionInset * scale
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            HStack(spacing: 0) {
                SectionLabel(Copy.quotaZoneTitle, scale: scale)
                if !input.state.quotaProviders.isEmpty {
                    Spacer(minLength: Theme.Component.sectionTrailingGap * scale)
                    let other = input.preferences.selectedLimit.other
                    QuotaSwapButton(kind: other, scale: scale) { input.onSelectLimit(other) }
                }
            }
            if axis == .horizontal {
                ViewThatFits(in: .horizontal) {
                    cards(HStackLayout(alignment: .top, spacing: spacing))
                    cards(VStackLayout(alignment: .leading, spacing: spacing))
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                ViewThatFits(in: .vertical) {
                    cards(QuotaColumnLayout(windowHeight: windowHeight, scale: scale, spacing: spacing))
                        .padding(inset)
                    ZoneScroll {
                        cards(VStackLayout(alignment: .leading, spacing: spacing))
                            .padding(inset)
                    }
                }
                .padding(-inset)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cards(_ layout: some Layout) -> some View {
        layout {
            ForEach(input.state.quotaProviders, id: \.self) { provider in
                QuotaCard(
                    provider: provider, display: input.state.limits[provider],
                    integration: input.state.integrations[provider], burns: input.state.burn[provider],
                    selected: input.preferences.selectedLimit, now: input.now, scale: scale,
                    isFiltering: input.filter.current == provider, onToggleFilter: { input.filter.toggle(provider) }
                )
            }
        }
    }
}
