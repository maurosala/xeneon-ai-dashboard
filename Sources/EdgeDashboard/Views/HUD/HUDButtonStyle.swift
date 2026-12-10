import SwiftUI

extension ButtonStyle where Self == HUDButtonStyle {
    /// The console button of the top bar: rounded surface, thin border, uppercase Space Grotesk label.
    static var hud: HUDButtonStyle { HUDButtonStyle() }

    /// A button that shows a mode: pressed while `isActive` (STATISTICS while the detail shows the statistics).
    static func hud(isActive: Bool) -> HUDButtonStyle { HUDButtonStyle(tone: isActive ? .active : .plain) }

    /// An icon-only button, as wide as it is tall (⚙).
    static var hudSquare: HUDButtonStyle { HUDButtonStyle(size: .square) }

    /// A slimmer button that fits a section label's line (the detail header's controls).
    static var hudCompact: HUDButtonStyle { HUDButtonStyle(size: .compact) }

    /// `hudCompact` in amber while `isAlerting` (SHOW MOST URGENT while a request is unseen).
    static func hudCompact(isAlerting: Bool) -> HUDButtonStyle {
        HUDButtonStyle(size: .compact, tone: isAlerting ? .alerting : .plain)
    }

    /// The detail's main action at the bottom, full width with a working-colour border ("OPEN SESSION · Terminal").
    static var hudAction: HUDButtonStyle { HUDButtonStyle(size: .fullWidth, tone: .action) }
}

/// How much room a console button takes.
enum HUDButtonSize {
    case regular, compact, square, fullWidth
}

/// What a console button says about itself: nothing, the mode shown, an alert, the panel's main action.
enum HUDButtonTone {
    case plain, active, alerting, action
}

struct HUDButtonStyle: ButtonStyle {
    var size = HUDButtonSize.regular
    var tone = HUDButtonTone.plain

    func makeBody(configuration: Configuration) -> some View {
        HUDButtonFace(label: configuration.label, isPressed: configuration.isPressed, size: size, tone: tone)
    }
}

/// The console look of a button or menu label; `scale` comes from `\.hudScale`.
struct HUDButtonFace<Label: View>: View {
    let label: Label
    var isPressed = false
    var size = HUDButtonSize.regular
    var tone = HUDButtonTone.plain
    @Environment(\.hudScale) private var scale
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.HUDButton.radius * scale, style: .continuous)
        label
            .font(.hudDisplay(size: fontSize, scale: scale, weight: .medium))
            .tracking(Theme.tracking(Theme.HUDButton.tracking, size: fontSize, scale: scale))
            .textCase(.uppercase)
            .lineLimit(1)
            .foregroundStyle(textColor)
            .padding(.horizontal, paddingH * scale)
            .padding(.vertical, paddingV * scale)
            .frame(maxWidth: size == .fullWidth ? .infinity : nil)
            .background {
                ZStack {
                    shape.fill(Theme.Palette.cardFollowedBase.opacity(surfaceOpacity))
                    shape.fill(accent.opacity(fillOpacity))
                }
            }
            .overlay(shape.strokeBorder(
                border,
                lineWidth: (increaseContrast ? Theme.Glass.highContrastBorderWidth : Theme.HUDButton.borderWidth) * scale
            ))
            .shadow(color: glowColor, radius: Theme.HUDButton.alertGlow * scale)
            .contentShape(shape)
            .fixedSize(horizontal: size != .fullWidth, vertical: true)
    }

    private var paddingH: CGFloat {
        switch size {
        case .regular, .compact, .fullWidth: Theme.HUDButton.paddingH
        case .square: Theme.HUDButton.paddingV
        }
    }

    private var fontSize: CGFloat {
        size == .compact ? Theme.HUDButton.compactFont : Theme.HUDButton.font
    }

    private var paddingV: CGFloat {
        size == .compact ? Theme.HUDButton.compactPaddingV : Theme.HUDButton.paddingV
    }

    /// Working colour for the mode and the action, amber for the alert.
    private var accent: Color { tone == .alerting ? Theme.Palette.waiting : Theme.Palette.working }

    private var textColor: Color {
        switch tone {
        case .plain, .action: Theme.Palette.textPrimary
        case .active: Theme.Palette.working
        case .alerting: Theme.Palette.waiting
        }
    }

    private var border: Color {
        switch tone {
        case .plain:
            increaseContrast
                ? Theme.Palette.borderBase.opacity(Theme.Component.highContrastBorderOpacity)
                : Theme.Palette.borderBase.opacity(Theme.HUDButton.borderOpacity)
        case .active, .action:
            accent.opacity(increaseContrast ? Theme.Component.highContrastBorderOpacity : Theme.HUDButton.accentBorderOpacity)
        case .alerting:
            accent
        }
    }

    private var surfaceOpacity: Double {
        tone == .action ? Theme.HUDButton.actionSurfaceOpacity : Theme.HUDButton.surfaceOpacity
    }

    private var fillOpacity: Double {
        if isPressed { return Theme.HUDButton.pressedFillOpacity }
        switch tone {
        case .plain, .action: return 0
        case .active: return Theme.HUDButton.activeFillOpacity
        case .alerting: return Theme.HUDButton.alertFillOpacity
        }
    }

    private var glowColor: Color { tone == .alerting ? Theme.Palette.hotGlow : .clear }
}

extension EnvironmentValues {
    /// The layout scale, for pieces (button styles, menu labels) that cannot take it as a parameter. Set by the top bar.
    @Entry var hudScale: CGFloat = 1
}
