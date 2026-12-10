import SwiftUI

/// A capsule with a dot and an uppercase mono state ("NEEDS YOU 2"). `isProminent` gives it a solid border and a glow.
struct StatusPill: View {
    let text: String
    let color: Color
    var isProminent = false
    let scale: CGFloat

    var body: some View {
        HStack(spacing: Theme.Component.pillGap * scale) {
            StatusDot(color: color, pulses: false, scale: scale)
            Text(text)
                .consoleMono(Theme.Component.pillFont, tracking: Theme.Component.pillTracking, scale: scale, weight: .bold)
                .textCase(.uppercase)
                .foregroundStyle(color)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, Theme.Component.pillPaddingH * scale)
        .padding(.vertical, Theme.Component.pillPaddingV * scale)
        .background {
            Capsule().fill(color.opacity(isProminent ? Theme.Component.prominentFillOpacity : Theme.Component.pillFillOpacity))
        }
        .overlay {
            Capsule().strokeBorder(
                isProminent ? color : color.opacity(Theme.Component.pillBorderOpacity), lineWidth: scale
            )
        }
        .shadow(
            color: isProminent ? color.opacity(Theme.Component.prominentGlowOpacity) : .clear,
            radius: Theme.Component.prominentGlow * scale
        )
    }
}
