import SwiftUI

extension ButtonStyle where Self == HUDButtonStyle {
    /// Thin-bordered glass button of the top bar: uppercase mono label, brighter fill while pressed.
    static var hud: HUDButtonStyle { HUDButtonStyle() }

    /// A HUD button that shows a mode: lit while `isActive` (STATISTICS while the detail shows the statistics).
    static func hud(isActive: Bool) -> HUDButtonStyle { HUDButtonStyle(isActive: isActive) }

    /// A slimmer HUD button that fits a section label's line (the detail header's controls).
    static var hudCompact: HUDButtonStyle { HUDButtonStyle(isCompact: true) }

    /// `hudCompact` in amber while `isAlerting` (SHOW MOST URGENT while a request is unseen).
    static func hudCompact(isAlerting: Bool) -> HUDButtonStyle { HUDButtonStyle(isCompact: true, isAlerting: isAlerting) }
}

struct HUDButtonStyle: ButtonStyle {
    var isActive = false
    var isCompact = false
    var isAlerting = false

    func makeBody(configuration: Configuration) -> some View {
        HUDButtonFace(
            label: configuration.label, isPressed: configuration.isPressed, isActive: isActive, isCompact: isCompact,
            isAlerting: isAlerting
        )
    }
}

/// The HUD look of a button or menu label; `scale` comes from `\.hudScale`.
struct HUDButtonFace<Label: View>: View {
    let label: Label
    var isPressed = false
    var isActive = false
    var isCompact = false
    var isAlerting = false
    @Environment(\.hudScale) private var scale
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let shape = Rectangle()
        label
            .hudMono(Theme.FontSize.hudButton, tracking: Theme.Tracking.hudButton, scale: scale)
            .textCase(.uppercase)
            .lineLimit(1)
            .foregroundStyle(textColor)
            .padding(.horizontal, Theme.HUDButton.paddingH * scale)
            .padding(.vertical, (isCompact ? Theme.HUDButton.compactPaddingV : Theme.HUDButton.paddingV) * scale)
            .background(shape.fill(tint.opacity(fillOpacity)))
            .overlay(shape.strokeBorder(
                tint.opacity(isEmphasized ? Theme.Glass.highContrastBorderOpacity : Theme.HUDButton.borderOpacity),
                lineWidth: (increaseContrast ? Theme.Glass.highContrastBorderWidth : Theme.HUDButton.borderWidth) * scale
            ))
            .shadow(color: glowColor, radius: (isAlerting ? Theme.HUDButton.alertGlow : Theme.HUDButton.activeGlow) * scale)
            .contentShape(shape)
            .fixedSize()
    }

    /// Cyan, amber while alerting.
    private var tint: Color { isAlerting ? Theme.Palette.waiting : Theme.Palette.cyan }

    private var isEmphasized: Bool { increaseContrast || isActive || isAlerting }

    private var textColor: Color {
        if isAlerting { return Theme.Palette.waiting }
        return increaseContrast || isActive ? Theme.Palette.textPrimary : Theme.Palette.ice
    }

    private var glowColor: Color {
        if isAlerting { return Theme.Palette.hotGlow }
        return isActive ? Theme.Palette.labelGlow : .clear
    }

    private var fillOpacity: Double {
        if isPressed { return Theme.HUDButton.pressedFillOpacity }
        return isActive ? Theme.HUDButton.activeFillOpacity : Theme.HUDButton.fillOpacity
    }
}

extension EnvironmentValues {
    /// The layout scale, for pieces (button styles, menu labels) that cannot take it as a parameter. Set by the top bar.
    @Entry var hudScale: CGFloat = 1
}
