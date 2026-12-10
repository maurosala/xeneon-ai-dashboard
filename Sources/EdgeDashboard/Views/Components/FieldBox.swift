import SwiftUI

/// A dark box for a technical value (a path, a command, an id) in mono; `tint` colours the text and its border.
struct FieldBox: View {
    let text: String
    var tint: Color?
    let scale: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Component.fieldRadius * scale, style: .continuous)
        Text(text)
            .font(.hudMono(size: Theme.Component.fieldFont, scale: scale))
            .foregroundStyle(tint ?? Theme.Palette.textPrimary)
            .padding(.horizontal, Theme.Component.fieldPaddingH * scale)
            .padding(.vertical, Theme.Component.fieldPaddingV * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { shape.fill(Theme.Palette.fieldBox.opacity(Theme.Component.fieldFillOpacity)) }
            .overlay {
                shape.strokeBorder(
                    tint.map { $0.opacity(Theme.Component.fieldTintBorderOpacity) } ?? Theme.Palette.border,
                    lineWidth: scale
                )
            }
    }
}
