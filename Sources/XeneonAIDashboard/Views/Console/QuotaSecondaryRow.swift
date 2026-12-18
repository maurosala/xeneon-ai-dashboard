import SwiftUI
import DashboardCore

/// One window as a row under the ring: "7D ▮▮▮▮▯▯ 66%   RESETS IN 3D" for the window not in the ring, "7D ▮▮▮▮▯▯ 66%
/// CLAUDE AND GPT MODELS" for a model group (`QuotaGroupRows`). The value (by the bar) and the note (at the row's end)
/// share a fixed width, so the bars of all the cards are equally long and compare at a glance. The bar fills with the
/// remaining share, like the ring. Not a button: ⇄ in the ACCOUNT QUOTA heading swaps the windows, a tap here is the
/// card's (the provider filter).
struct QuotaSecondaryRow: View {
    let kind: LimitWindowKind
    let window: LimitDisplay
    /// What the bar fills (`ProviderLimitDisplay.barFraction` for the window not in the ring).
    let fraction: Double
    /// The text after the value: when the window resets, or the group's name (truncated when long).
    let note: String?
    let color: Color
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        HStack(spacing: Theme.Quota.secondaryItemGap * scale) {
            Text(Copy.windowLabel(kind))
                .fixedSize()
            SegmentedBar(fraction: fraction, color: color, scale: scale)
            readout
                .frame(width: Theme.Quota.rowReadoutWidth * scale)
        }
        .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale)
        .textCase(.uppercase)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private var readout: some View {
        HStack(spacing: 0) {
            Text(QuotaText.value(window))
                .foregroundStyle(Theme.Palette.textPrimary)
                .fixedSize()
            Spacer(minLength: Theme.Quota.secondaryItemGap * scale)
            if let note {
                Text(note)
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                    .truncationMode(.tail)
                    .layoutPriority(1)
            }
        }
    }
}
