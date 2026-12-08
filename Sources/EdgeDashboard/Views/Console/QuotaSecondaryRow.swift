import SwiftUI
import DashboardCore

/// The window not in the ring, as one row: "7G ▮▮▮▮▯▯ 66% · RESET TRA 3G 4H ⇄". Tapping it shows that window in the
/// ring (saved in `ConsolePreferences.selectedLimit`). The bar fills with the remaining share, like the ring.
struct QuotaSecondaryRow: View {
    let kind: LimitWindowKind
    let window: LimitDisplay
    let color: Color
    let now: Date
    let scale: CGFloat
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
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
                Spacer(minLength: 0)
                Image(systemName: Theme.Symbol.swapWindow)
            }
            .hudMono(Theme.FontSize.quotaSecondary, tracking: Theme.Tracking.quotaSecondary, scale: scale)
            .textCase(.uppercase)
            .lineLimit(1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Copy.switchWindowHint)
    }
}
