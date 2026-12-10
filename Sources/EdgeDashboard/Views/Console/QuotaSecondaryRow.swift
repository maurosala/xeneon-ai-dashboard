import SwiftUI
import DashboardCore

/// The window not in the ring, as one row: "7D ▮▮▮▮▯▯ 66% · RESETS IN 3D 4H". The bar fills with the remaining share,
/// like the ring. Not a button: ⇄ in the header swaps the windows, a tap here is the card's (the provider filter).
struct QuotaSecondaryRow: View {
    let kind: LimitWindowKind
    let window: LimitDisplay
    let color: Color
    let now: Date
    let scale: CGFloat

    var body: some View {
        HStack(spacing: Theme.Quota.secondaryItemGap * scale) {
            Text(Copy.windowLabel(kind))
            SegmentedBar(
                fraction: window.remainingFraction, color: color,
                width: Theme.Quota.secondaryBarWidth * scale, scale: scale
            )
            Text(QuotaText.value(window))
                .minimumScaleFactor(Theme.Ring.valueMinimumScale)
            if let reset = QuotaText.reset(window, now: now) {
                Text(Copy.middleDot)
                Text(reset)
            }
        }
        .hudMono(Theme.FontSize.quotaSecondary, tracking: Theme.Tracking.quotaSecondary, scale: scale)
        .textCase(.uppercase)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
