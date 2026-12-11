import SwiftUI
import DashboardCore

/// The window not in the ring, as one row: "7D ▮▮▮▮▯▯ 66%   RESETS IN 3D". The bar takes the width the row leaves and
/// fills with the remaining share, like the ring. Not a button: ⇄ in the ACCOUNT QUOTA heading swaps the windows, a
/// tap here is the card's (the provider filter).
struct QuotaSecondaryRow: View {
    let kind: LimitWindowKind
    let window: LimitDisplay
    let color: Color
    let now: Date
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        HStack(spacing: Theme.Quota.secondaryItemGap * scale) {
            Text(Copy.windowLabel(kind))
            SegmentedBar(fraction: window.remainingFraction, color: color, scale: scale)
            Text(QuotaText.value(window))
                .foregroundStyle(Theme.Palette.textPrimary)
                .layoutPriority(1)
            if let reset = QuotaText.reset(window, now: now) {
                Text(reset)
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                    .layoutPriority(1)
            }
        }
        .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale)
        .textCase(.uppercase)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}
