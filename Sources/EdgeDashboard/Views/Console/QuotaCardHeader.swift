import SwiftUI
import DashboardCore

/// A card's header line: the provider name in DIN, in its color, and the card's tags; at the right, the time of the
/// reading ("14:47", "YESTERDAY 23:40") and ⇄. When the tags do not fit they drop under the name; the time and ⇄ stay on
/// the name's line, and the name never truncates.
struct QuotaCardHeader: View {
    let provider: Provider
    var isDivergent = false
    /// `QuotaText.stamp`; nil shows nothing (no reading: the card's status line says so).
    var stamp: String?
    /// Only on a card showing a readout with two windows.
    var swap: QuotaSwapButton?
    let scale: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Quota.headerGap * scale) {
                name
                QuotaTags(isDivergent: isDivergent, scale: scale)
                Spacer(minLength: 0)
                trailing
            }
            VStack(alignment: .leading, spacing: Theme.Quota.headerLineGap * scale) {
                HStack(spacing: Theme.Quota.headerGap * scale) {
                    name
                    Spacer(minLength: 0)
                    trailing
                }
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

    @ViewBuilder
    private var trailing: some View {
        if let stamp {
            Text(stamp)
                .hudMono(Theme.FontSize.quotaMeta, tracking: Theme.Tracking.quotaMeta, scale: scale)
                .textCase(.uppercase)
                .fixedSize()
        }
        if let swap { swap }
    }
}

/// ⇄: shows the other window in the ring (saved in `ConsolePreferences.selectedLimit`). Its own button, so a tap on
/// it never reaches the card's tap (the provider filter): SwiftUI gives the child's gesture priority over the
/// parent's. The tap area reaches past the symbol (`Theme.Quota.swapTouchInset`) without changing the layout.
struct QuotaSwapButton: View {
    /// The window it shows, read as its label ("7g").
    let kind: LimitWindowKind
    let scale: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: Theme.Symbol.swapWindow)
                .hudMono(Theme.FontSize.quotaMeta, tracking: Theme.Tracking.quotaMeta, scale: scale)
                .padding(Theme.Quota.swapTouchInset * scale)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(-Theme.Quota.swapTouchInset * scale)
        .accessibilityLabel(Copy.windowLabel(kind))
        .accessibilityHint(Copy.switchWindowHint)
    }
}

/// The card's tags: "FONTI DIVERGENTI" when two fresh readings disagree by more than the threshold.
struct QuotaTags: View {
    let isDivergent: Bool
    let scale: CGFloat
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        if isDivergent {
            Text(Copy.divergentSources)
                .hudMono(Theme.FontSize.quotaTag, tracking: Theme.Tracking.quotaTag, scale: scale)
                .textCase(.uppercase)
                .foregroundStyle(Theme.Palette.ice)
                .padding(.horizontal, Theme.Quota.tagPaddingH * scale)
                .padding(.vertical, Theme.Quota.tagPaddingV * scale)
                .overlay(Rectangle().strokeBorder(
                    Theme.Palette.ice.opacity(increaseContrast ? Theme.Glass.highContrastBorderOpacity : Theme.Quota.tagBorderOpacity),
                    lineWidth: Theme.Quota.tagBorder * scale
                ))
                .fixedSize()
        }
    }
}
