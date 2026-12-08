import SwiftUI
import DashboardCore

/// Mono line under a card: where the reading comes from and how fresh it is, "rilevata dalle sessioni · letta alle
/// 14:47". It wraps onto two lines when one does not fit (the API label is long).
struct QuotaSourceLine: View {
    let display: ProviderLimitDisplay
    let now: Date
    let scale: CGFloat

    var body: some View {
        let text = QuotaText.source(display, now: now)
        ViewThatFits(in: .horizontal) {
            Text([text.source, text.freshness].compactMap(\.self).joined(separator: Copy.separator))
            VStack(alignment: .leading, spacing: Theme.Quota.sourceLineGap * scale) {
                Text(text.source)
                if let freshness = text.freshness { Text(freshness) }
            }
        }
        .hudMono(Theme.FontSize.quotaSource, tracking: Theme.Tracking.quotaSource, scale: scale)
        .lineLimit(1)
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
