import SwiftUI
import DashboardCore

/// The selected window: a small ring filled with the remaining share (its window, "5H" or "7G", in the center) and,
/// beside it, the name, "RESIDUO 38%" with the value as the most prominent text of the card, and the reset time.
/// A passed reset reads "in attesa di aggiornamento" with no percentage; no data reads "RESIDUO —" and "Non
/// disponibile".
struct QuotaRingSection: View {
    let provider: Provider
    let window: LimitDisplay
    let kind: LimitWindowKind
    let isDivergent: Bool
    let now: Date
    let scale: CGFloat

    private var color: Color { Theme.Palette.provider(provider) }

    var body: some View {
        HStack(spacing: Theme.Quota.ringGap * scale) {
            HUDRing(
                fraction: window.remainingFraction, value: "", unit: Copy.windowLabel(kind),
                color: color, box: Theme.Quota.ringBox * scale, scale: scale
            )
            VStack(alignment: .leading, spacing: 0) {
                QuotaCardHeader(provider: provider, isDivergent: isDivergent, scale: scale)
                readout
                if let reset = QuotaText.reset(window, now: now) {
                    Text(reset)
                        .hudMono(Theme.FontSize.quotaMeta, tracking: Theme.Tracking.quotaMeta, scale: scale)
                        .textCase(.uppercase)
                }
            }
            .lineLimit(1)
            // All the width the ring leaves: without it the stack offers the text an equal share and it shrinks.
            .layoutPriority(1)
        }
    }

    @ViewBuilder
    private var readout: some View {
        if case .resetSinceObserved = window {
            Text(Copy.awaitingUpdate)
                .hudMono(Theme.FontSize.quotaAwaiting, tracking: Theme.Tracking.quotaMeta, scale: scale)
                .textCase(.uppercase)
                .foregroundStyle(Theme.Palette.ice)
                .lineLimit(Theme.Quota.awaitingLineLimit)
                .minimumScaleFactor(Theme.Quota.awaitingMinimumScale)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Quota.readoutGap * scale) {
                Text(Copy.remaining)
                    .hudMono(Theme.FontSize.remainingLabel, tracking: Theme.Tracking.remainingLabel, scale: scale)
                    .textCase(.uppercase)
                value
            }
        }
    }

    @ViewBuilder
    private var value: some View {
        let text = Text(QuotaText.remaining(window) ?? Copy.missingValue)
            .hudDisplay(Theme.FontSize.remainingValue, tracking: Theme.Tracking.remainingValue, scale: scale)
        if QuotaText.remaining(window) != nil {
            text.foregroundStyle(color).shadow(color: color, radius: Theme.Quota.valueGlow * scale)
        } else {
            text
        }
    }
}
