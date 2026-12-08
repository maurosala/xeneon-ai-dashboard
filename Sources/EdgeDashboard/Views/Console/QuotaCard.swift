import SwiftUI
import DashboardCore

/// One provider's quota card: the ring section on the selected window (remaining share, larger than the ring), the
/// other window as a tappable secondary row, then the source and freshness line. A provider whose integration gives
/// no reading (`QuotaCardStatus`: not installed, signed out, unsupported version, API account, needs setup) shows its
/// status line under the name instead, or under its reading when it only needs a sign-in; one with no display at
/// all, "nessuna lettura".
struct QuotaCard: View {
    let provider: Provider
    let display: ProviderLimitDisplay?
    let integration: IntegrationStatus?
    let selected: LimitWindowKind
    let now: Date
    let scale: CGFloat
    /// The window to show in the ring (the secondary row's).
    let onSelect: (LimitWindowKind) -> Void

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Quota.rowGap * scale) {
            if let display, showsReadout {
                QuotaRingSection(
                    provider: provider, window: display.window(selected), kind: selected,
                    isDivergent: display.isDivergent, now: now, scale: scale
                )
                QuotaSecondaryRow(
                    kind: selected.other, window: display.window(selected.other),
                    color: Theme.Palette.provider(provider), now: now, scale: scale
                ) { onSelect(selected.other) }
                QuotaSourceLine(display: display, now: now, scale: scale)
                if let statusLine { statusText(statusLine) }
            } else {
                QuotaCardHeader(provider: provider, isDivergent: false, scale: scale)
                statusText(statusLine ?? Copy.noReading)
            }
        }
        .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.Quota.paddingH * scale)
        .padding(.vertical, Theme.Quota.paddingV * scale)
        .glassPanel(scale: scale)
        .accessibilityElement(children: .contain)
    }

    /// A reading was taken (an unavailable display has none).
    private var hasReading: Bool { display?.observedAt != nil }

    private var statusLine: String? { QuotaText.status(integration, provider: provider, hasReading: hasReading) }

    /// The ring and rows: without a status line whenever there is a display (even with no reading yet, "—"); with
    /// one only over a reading the status keeps (`QuotaCardStatus.showsReading`).
    private var showsReadout: Bool {
        statusLine == nil || QuotaCardStatus.showsReading(status: integration, hasReading: hasReading)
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
