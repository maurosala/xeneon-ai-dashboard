import SwiftUI
import DashboardCore

/// One provider's quota card: the ring section on the selected window (remaining share, larger than the ring; the
/// other window when only that one has a reading: `QuotaWindowChoice`; the primary group's name when other groups are
/// listed), with the time of the reading and ⇄ at the header's right, the other window as a row, then the model groups
/// after the primary one (`QuotaGroupRows`). A provider whose integration gives no reading (`QuotaCardStatus`: not
/// installed, signed out, unsupported version, API account, needs setup) shows its status line under the name instead,
/// or under its reading when the status leaves it valid (not installed, signed out: Ruling R3); one with no display at
/// all, "nessuna lettura".
///
/// The whole card is a button: a tap filters the session list to its provider, or clears the filter when it is
/// already on (`SessionProviderFilter`); the filtering card wears the pinned row's outline. ⇄ keeps its own tap.
struct QuotaCard: View {
    let provider: Provider
    let display: ProviderLimitDisplay?
    let integration: IntegrationStatus?
    let selected: LimitWindowKind
    let now: Date
    /// Regular, or compact on the Edge (`Theme.Quota`).
    let style: QuotaCardStyle
    let scale: CGFloat
    /// The session list shows only this provider.
    let isFiltering: Bool
    /// A tap anywhere on the card but ⇄.
    let onToggleFilter: () -> Void
    /// The window to show in the ring (⇄), saved as the preference. A fallback never calls it.
    let onSelect: (LimitWindowKind) -> Void

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        VStack(alignment: .leading, spacing: style.rowGap * scale) {
            if let display, showsReadout {
                let shown = QuotaWindowChoice.shown(selected: selected, display: display)
                QuotaRingSection(
                    provider: provider, window: display.window(shown), kind: shown,
                    header: header(display, swapTo: shown.other),
                    groupName: display.primaryGroupName, now: now, style: style, scale: scale
                )
                QuotaSecondaryRow(
                    kind: shown.other, window: display.window(shown.other),
                    color: Theme.Palette.provider(provider), now: now, scale: scale
                )
                if !display.groupsAfterPrimary.isEmpty {
                    QuotaGroupRows(
                        groups: display.groupsAfterPrimary, selected: selected,
                        color: Theme.Palette.provider(provider), scale: scale
                    )
                }
                if let status { statusText(Copy.quotaStatus(status, provider: provider)) }
            } else {
                QuotaCardHeader(provider: provider, scale: scale)
                statusText(status.map { Copy.quotaStatus($0, provider: provider) } ?? Copy.noReading)
            }
        }
        .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Quota.paddingH * scale)
        .padding(.vertical, style.paddingV * scale)
        .glassPanel(scale: scale)
        .overlay { if isFiltering { SelectionOutline(scale: scale) } }
        // The padding and the gaps are the card's too; ⇄, a child button, keeps its taps.
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleFilter)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.providerName(provider))
        .accessibilityHint(isFiltering ? Copy.showAllSessionsHint : Copy.showOnlySessionsHint(provider))
        .accessibilityAddTraits(isFiltering ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onToggleFilter)
    }

    private var status: QuotaCardStatus? { integration.flatMap(QuotaCardStatus.make) }

    /// The ring and rows: without a status line whenever there is a display (even with no reading yet, "—"); with
    /// one only over a reading the status keeps (`QuotaCardStatus.showsReadout`).
    private var showsReadout: Bool {
        QuotaCardStatus.showsReadout(integration: integration, hasReading: display?.hasReading ?? false)
    }

    private func header(_ display: ProviderLimitDisplay, swapTo other: LimitWindowKind) -> QuotaCardHeader {
        QuotaCardHeader(
            provider: provider, isDivergent: display.isDivergent, stamp: QuotaText.stamp(display, now: now),
            swap: QuotaSwapButton(kind: other, scale: scale) { onSelect(other) }, scale: scale
        )
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .hudMono(Theme.FontSize.quotaSetup, tracking: Theme.Tracking.quotaSetup, scale: scale)
            .fixedSize(horizontal: false, vertical: true)
    }
}
