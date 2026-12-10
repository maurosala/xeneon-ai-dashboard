import SwiftUI
import DashboardCore

/// Provider name as a small rounded tag in the provider colour: tinted fill and border, bold uppercase mono.
/// `text` replaces the name ("ONLY CLAUDE").
struct ProviderTag: View {
    let provider: Provider
    var text: String?
    let scale: CGFloat

    var body: some View {
        let color = Theme.Palette.provider(provider)
        let shape = RoundedRectangle(cornerRadius: Theme.Component.tagRadius * scale, style: .continuous)
        Text(text ?? Copy.providerName(provider))
            .consoleMono(Theme.Component.tagFont, tracking: Theme.Component.tagTracking, scale: scale, weight: .bold)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Theme.Component.tagPaddingH * scale)
            .padding(.vertical, Theme.Component.tagPaddingV * scale)
            .background { shape.fill(color.opacity(Theme.Component.tagFillOpacity)) }
            .overlay { shape.strokeBorder(color.opacity(Theme.Component.tagBorderOpacity), lineWidth: scale) }
    }
}
