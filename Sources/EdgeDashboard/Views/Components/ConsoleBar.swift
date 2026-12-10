import SwiftUI

extension View {
    /// The console's top bar or ticker strip behind the view: the darker bar colour, edge to edge, and a hairline on the
    /// side that faces the zones. Opaque under `\.reduceTransparency`; a denser line under `\.increaseContrast`.
    func consoleBar(divider edge: VerticalEdge, opacity: Double, scale: CGFloat) -> some View {
        modifier(ConsoleBar(edge: edge, opacity: opacity, scale: scale))
    }
}

struct ConsoleBar: ViewModifier {
    let edge: VerticalEdge
    let opacity: Double
    let scale: CGFloat
    @Environment(\.reduceTransparency) private var reduceTransparency
    @Environment(\.increaseContrast) private var increaseContrast

    func body(content: Content) -> some View {
        content
            .background { Theme.Palette.bar.opacity(reduceTransparency ? 1 : opacity) }
            .overlay(alignment: edge == .top ? .top : .bottom) {
                Rectangle()
                    .fill(Theme.Palette.borderBase.opacity(
                        increaseContrast ? Theme.Component.highContrastBorderOpacity : Theme.Component.barDividerOpacity
                    ))
                    .frame(height: Theme.Component.cardBorderWidth * scale)
            }
    }
}
