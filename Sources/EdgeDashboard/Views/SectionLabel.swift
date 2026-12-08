import SwiftUI

/// Uppercase section heading; parts can be colored individually ("Sessioni · 2 aspettano te").
struct SectionLabel: View {
    struct Part {
        let text: String
        var color: Color = Theme.Palette.textMuted
    }

    let parts: [Part]
    let scale: CGFloat

    init(_ text: String, color: Color = Theme.Palette.textMuted, scale: CGFloat) {
        self.init(parts: [Part(text: text, color: color)], scale: scale)
    }

    init(parts: [Part], scale: CGFloat) {
        self.parts = parts
        self.scale = scale
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                if index > 0 { Text(Copy.separator).foregroundStyle(Theme.Palette.textMuted) }
                Text(part.text).foregroundStyle(part.color)
            }
        }
        .font(.dashboard(Theme.FontSize.label, scale: scale, weight: .medium))
        .tracking(Theme.FontSize.label * scale * Theme.labelTrackingEm)
        .textCase(.uppercase)
        .lineLimit(1)
    }
}
