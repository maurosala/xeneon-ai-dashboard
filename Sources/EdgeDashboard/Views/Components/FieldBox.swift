import SwiftUI

/// A dark box for a technical value (a path, a command, an id) in mono. `tint` colours its border (a request's tool
/// and command in amber), `textColor` its text. Line limit and truncation come from the environment.
struct FieldBox: View {
    let text: String
    var tint: Color?
    var textColor = Theme.Palette.textPrimary
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Component.fieldRadius * scale, style: .continuous)
        Text(text)
            .font(.consoleMono(size: Theme.Component.fieldFont, scale: scale))
            .foregroundStyle(textColor)
            .padding(.horizontal, Theme.Component.fieldPaddingH * scale)
            .padding(.vertical, Theme.Component.fieldPaddingV * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { shape.fill(Theme.Palette.fieldBox.opacity(Theme.Component.fieldFillOpacity)) }
            .overlay { shape.strokeBorder(border, lineWidth: Theme.Component.cardBorderWidth * scale) }
    }

    private var border: Color {
        if let tint {
            return tint.opacity(increaseContrast ? Theme.Component.highContrastBorderOpacity : Theme.Component.fieldTintBorderOpacity)
        }
        return increaseContrast
            ? Theme.Palette.borderBase.opacity(Theme.Component.highContrastBorderOpacity) : Theme.Palette.border
    }
}
