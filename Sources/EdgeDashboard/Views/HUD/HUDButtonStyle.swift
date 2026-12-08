import SwiftUI

extension ButtonStyle where Self == HUDButtonStyle {
    /// Thin-bordered glass button of the top bar: uppercase mono label, brighter fill while pressed.
    static var hud: HUDButtonStyle { HUDButtonStyle() }
}

struct HUDButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HUDButtonFace(label: configuration.label, isPressed: configuration.isPressed)
    }
}

/// The HUD look of a button or menu label; `scale` comes from `\.hudScale`.
struct HUDButtonFace<Label: View>: View {
    let label: Label
    var isPressed = false
    @Environment(\.hudScale) private var scale
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let shape = Rectangle()
        label
            .hudMono(Theme.FontSize.hudButton, tracking: Theme.Tracking.hudButton, scale: scale)
            .textCase(.uppercase)
            .lineLimit(1)
            .foregroundStyle(increaseContrast ? Theme.Palette.textPrimary : Theme.Palette.ice)
            .padding(.horizontal, Theme.HUDButton.paddingH * scale)
            .padding(.vertical, Theme.HUDButton.paddingV * scale)
            .background(shape.fill(Theme.Palette.cyan.opacity(
                isPressed ? Theme.HUDButton.pressedFillOpacity : Theme.HUDButton.fillOpacity
            )))
            .overlay(shape.strokeBorder(
                Theme.Palette.cyan.opacity(increaseContrast ? Theme.Glass.highContrastBorderOpacity : Theme.HUDButton.borderOpacity),
                lineWidth: (increaseContrast ? Theme.Glass.highContrastBorderWidth : Theme.HUDButton.borderWidth) * scale
            ))
            .contentShape(shape)
            .fixedSize()
    }
}

extension EnvironmentValues {
    /// The layout scale, for pieces (button styles, menu labels) that cannot take it as a parameter. Set by the top bar.
    @Entry var hudScale: CGFloat = 1
}
