import SwiftUI
import DashboardCore

/// How fast the ring's window is being used: "BURN" and the current rate ("12%/h", "—" when unknown) in the
/// provider colour, over a sparkline of the last three hours (`QuotaBurn`), in a box faintly tinted with that colour.
/// Without a burn, "—" over a flat baseline.
struct QuotaBurnBox: View {
    let burn: QuotaBurn?
    let color: Color
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Quota.burnRadius * scale, style: .continuous)
        VStack(alignment: .leading, spacing: Theme.Quota.burnGap * scale) {
            HStack(spacing: Theme.Quota.burnGap * scale) {
                Text(BurnCopy.label)
                    .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
                Spacer(minLength: 0)
                Text(BurnFormatter.rate(burn?.current))
                    .foregroundStyle(color)
            }
            .consoleMono(Theme.Quota.metaFont, tracking: Theme.Quota.metaTracking, scale: scale)
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Sparkline(values: burn?.buckets ?? [], color: color, scale: scale)
                .frame(height: Theme.Quota.sparklineHeight * scale)
        }
        .padding(.horizontal, Theme.Quota.burnPaddingH * scale)
        .padding(.vertical, Theme.Quota.burnPaddingV * scale)
        .frame(minWidth: Theme.Quota.burnMinWidth * scale, maxWidth: .infinity)
        .background { shape.fill(color.opacity(Theme.Quota.burnFillOpacity)) }
        .overlay {
            shape.strokeBorder(
                color.opacity(Theme.Quota.burnBorderOpacity),
                lineWidth: Theme.Quota.dividerWidth * scale
            )
        }
    }
}
