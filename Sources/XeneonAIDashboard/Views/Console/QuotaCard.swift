import SwiftUI
import DashboardCore

/// One provider's quota card, top to bottom: the header (dot and name, the time of the reading with ⟳, and ⇄); the
/// ring's window (`QuotaRingSection`: ring, remaining share, reset, burn box), the selected one or the other when
/// only that one has a reading (`QuotaWindowChoice`); a divider, then the other window as a row and the model groups
/// after the primary one (`QuotaGroupRows`). Given more height than it needs, the rows spread out. A provider whose
/// integration gives no reading (`QuotaCardStatus`: not installed, signed out, unsupported version, API account,
/// needs setup) shows its status line under the name instead, or under its reading when the status leaves it valid
/// (not installed, signed out: Ruling R3); one with no display at all, "no reading".
///
/// The whole card is a button: a tap filters the session list to its provider, or clears the filter when it is
/// already on (`SessionProviderFilter`); the filtering card is the bright "followed" card in the provider colour.
/// ⇄ keeps its own tap.
struct QuotaCard: View {
    let provider: Provider
    let display: ProviderLimitDisplay?
    let integration: IntegrationStatus?
    /// The provider's burn by window (`DashboardState.burn`); the ring's window picks its own.
    let burns: [LimitWindowKind: QuotaBurn]?
    let selected: LimitWindowKind
    let now: Date
    let scale: CGFloat
    /// The session list shows only this provider.
    let isFiltering: Bool
    /// A tap anywhere on the card but ⇄.
    let onToggleFilter: () -> Void
    /// The window to show in the ring (⇄), saved as the preference. A fallback never calls it.
    let onSelect: (LimitWindowKind) -> Void

    @Environment(\.increaseContrast) private var increaseContrast

    private var color: Color { Theme.Palette.provider(provider) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let display, showsReadout {
                readout(display)
            } else {
                QuotaCardHeader(provider: provider, scale: scale)
                    .padding(.bottom, Theme.Quota.rowGap * scale)
                statusText(status.map { Copy.quotaStatus($0, provider: provider) } ?? Copy.noReading)
                Spacer(minLength: 0)
            }
        }
        .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
        .padding(.horizontal, Theme.Quota.paddingH * scale)
        .padding(.vertical, Theme.Quota.paddingV * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .consoleCard(isFiltering ? .followed(color) : .neutral, scale: scale)
        // The padding and the gaps are the card's too; ⇄, a child button, keeps its taps.
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleFilter)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.providerName(provider))
        .accessibilityHint(isFiltering ? Copy.showAllSessionsHint : Copy.showOnlySessionsHint(provider))
        .accessibilityAddTraits(isFiltering ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onToggleFilter)
    }

    /// Header, ring row, then the other window and the groups under a divider; the rows spread over the card's height.
    @ViewBuilder
    private func readout(_ display: ProviderLimitDisplay) -> some View {
        let shown = QuotaWindowChoice.shown(selected: selected, display: display)
        let window = display.window(shown)
        header(display, swapTo: shown.other)
        Spacer(minLength: Theme.Quota.rowGap * scale)
        QuotaRingSection(
            provider: provider, window: window, kind: shown,
            burn: QuotaBurn.shown(in: burns, kind: shown, window: window), now: now, scale: scale
        )
        Spacer(minLength: Theme.Quota.rowGap * scale)
        VStack(alignment: .leading, spacing: Theme.Quota.groupRowGap * scale) {
            QuotaSecondaryRow(kind: shown.other, window: display.window(shown.other), color: color, now: now, scale: scale)
            if !display.groupsAfterPrimary.isEmpty {
                QuotaGroupRows(groups: display.groupsAfterPrimary, selected: selected, color: color, scale: scale)
            }
            if let status { statusText(Copy.quotaStatus(status, provider: provider)) }
        }
        .padding(.top, Theme.Quota.dividerGap * scale)
        .overlay(alignment: .top) { divider }
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.Palette.borderBase.opacity(Theme.Quota.dividerOpacity))
            .frame(height: Theme.Quota.dividerWidth * scale)
    }

    private var status: QuotaCardStatus? { integration.flatMap(QuotaCardStatus.make) }

    /// The ring and rows: without a status line whenever there is a display (even with no reading yet, "—"); with
    /// one only over a reading the status keeps (`QuotaCardStatus.showsReadout`).
    private var showsReadout: Bool {
        QuotaCardStatus.showsReadout(integration: integration, hasReading: display?.hasReading ?? false)
    }

    private func header(_ display: ProviderLimitDisplay, swapTo other: LimitWindowKind) -> QuotaCardHeader {
        QuotaCardHeader(
            provider: provider, isDivergent: display.isDivergent, groupName: display.primaryGroupName,
            stamp: QuotaText.stamp(display, now: now),
            swap: QuotaSwapButton(kind: other, scale: scale) { onSelect(other) }, scale: scale
        )
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .consoleMono(Theme.Quota.statusFont, tracking: Theme.Quota.statusTracking, scale: scale)
            .fixedSize(horizontal: false, vertical: true)
    }
}
