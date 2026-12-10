import SwiftUI
import DashboardCore

/// One provider's quota card: the ring section on the selected window (remaining share, larger than the ring; the
/// other window when only that one has a reading: `QuotaWindowChoice`; the primary group's name when other groups are
/// listed), the other window as a tappable secondary row, the model groups after the primary one (`QuotaGroupRows`),
/// then the source and freshness line. A provider whose integration gives no reading (`QuotaCardStatus`: not
/// installed, signed out, unsupported version, API account, needs setup) shows its status line under the name instead,
/// or under its reading when the status leaves it valid (not installed, signed out: Ruling R3); one with no display at
/// all, "nessuna lettura".
struct QuotaCard: View {
    let provider: Provider
    let display: ProviderLimitDisplay?
    let integration: IntegrationStatus?
    let selected: LimitWindowKind
    let now: Date
    /// Regular, or compact on the Edge (`Theme.Quota`).
    let style: QuotaCardStyle
    let scale: CGFloat
    /// The window to show in the ring (the secondary row's), saved as the preference. A fallback never calls it.
    let onSelect: (LimitWindowKind) -> Void

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        VStack(alignment: .leading, spacing: style.rowGap * scale) {
            if let display, showsReadout {
                let shown = QuotaWindowChoice.shown(selected: selected, display: display)
                QuotaRingSection(
                    provider: provider, window: display.window(shown), kind: shown, isDivergent: display.isDivergent,
                    groupName: display.primaryGroupName, now: now, style: style, scale: scale
                )
                QuotaSecondaryRow(
                    kind: shown.other, window: display.window(shown.other),
                    color: Theme.Palette.provider(provider), now: now, scale: scale
                ) { onSelect(shown.other) }
                if !display.groupsAfterPrimary.isEmpty {
                    QuotaGroupRows(
                        groups: display.groupsAfterPrimary, selected: selected,
                        color: Theme.Palette.provider(provider), scale: scale
                    )
                }
                QuotaSourceLine(display: display, now: now, scale: scale)
                if let status { statusText(Copy.quotaStatus(status, provider: provider)) }
            } else {
                QuotaCardHeader(provider: provider, isDivergent: false, scale: scale)
                statusText(status.map { Copy.quotaStatus($0, provider: provider) } ?? Copy.noReading)
            }
        }
        .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Quota.paddingH * scale)
        .padding(.vertical, style.paddingV * scale)
        .glassPanel(scale: scale)
        .accessibilityElement(children: .contain)
    }

    private var status: QuotaCardStatus? { integration.flatMap(QuotaCardStatus.make) }

    /// The ring and rows: without a status line whenever there is a display (even with no reading yet, "—"); with
    /// one only over a reading the status keeps (`QuotaCardStatus.showsReadout`).
    private var showsReadout: Bool {
        QuotaCardStatus.showsReadout(integration: integration, hasReading: display?.hasReading ?? false)
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .hudMono(Theme.FontSize.quotaSetup, tracking: Theme.Tracking.quotaSetup, scale: scale)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The provider name in DIN, in its color, with the card's tags on the right, or under it when both do not fit
/// (the name never truncates).
struct QuotaCardHeader: View {
    let provider: Provider
    let isDivergent: Bool
    let scale: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Quota.headerGap * scale) {
                name
                Spacer(minLength: 0)
                QuotaTags(isDivergent: isDivergent, scale: scale)
            }
            VStack(alignment: .leading, spacing: Theme.Quota.sourceLineGap * scale) {
                name
                QuotaTags(isDivergent: isDivergent, scale: scale)
            }
        }
    }

    private var name: some View {
        Text(Copy.providerName(provider))
            .hudDisplay(Theme.FontSize.quotaName, tracking: Theme.Tracking.quotaName, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.provider(provider))
            .fixedSize()
    }
}
