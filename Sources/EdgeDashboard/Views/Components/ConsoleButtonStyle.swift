import SwiftUI

extension ButtonStyle where Self == ConsoleButtonStyle {
    /// The console button of the top bar: rounded surface, thin border, uppercase Space Grotesk label.
    static var console: ConsoleButtonStyle { ConsoleButtonStyle() }

    /// A button that shows a mode: pressed while `isActive` (STATISTICS while the detail shows the statistics).
    static func console(isActive: Bool) -> ConsoleButtonStyle { ConsoleButtonStyle(tone: isActive ? .active : .plain) }

    /// An icon-only button, as wide as it is tall (⚙).
    static var consoleSquare: ConsoleButtonStyle { ConsoleButtonStyle(size: .square) }

    /// A slimmer button that fits a section label's line (the detail header's controls).
    static var consoleCompact: ConsoleButtonStyle { ConsoleButtonStyle(size: .compact) }

    /// `consoleCompact` in amber while `isAlerting` (SHOW MOST URGENT while a request is unseen).
    static func consoleCompact(isAlerting: Bool) -> ConsoleButtonStyle {
        ConsoleButtonStyle(size: .compact, tone: isAlerting ? .alerting : .plain)
    }

    /// The detail's main action at the bottom, full width with a working-colour border ("OPEN SESSION · Terminal").
    static var consoleAction: ConsoleButtonStyle { ConsoleButtonStyle(size: .fullWidth, tone: .action) }
}

/// How much room a console button takes.
enum ConsoleButtonSize {
    case regular, compact, square, fullWidth
}

/// What a console button says about itself: nothing, the mode shown, an alert, the panel's main action.
enum ConsoleButtonTone {
    case plain, active, alerting, action
}

struct ConsoleButtonStyle: ButtonStyle {
    var size = ConsoleButtonSize.regular
    var tone = ConsoleButtonTone.plain

    func makeBody(configuration: Configuration) -> some View {
        ConsoleButtonFace(label: configuration.label, isPressed: configuration.isPressed, size: size, tone: tone)
    }
}

/// The console look of a button or menu label; `scale` comes from `\.consoleScale`.
struct ConsoleButtonFace<Label: View>: View {
    let label: Label
    var isPressed = false
    var size = ConsoleButtonSize.regular
    var tone = ConsoleButtonTone.plain
    @Environment(\.consoleScale) private var scale
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.ConsoleButton.radius * scale, style: .continuous)
        label
            .font(.consoleDisplay(size: fontSize, scale: scale, weight: .medium))
            .tracking(Theme.tracking(Theme.ConsoleButton.tracking, size: fontSize, scale: scale))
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
                lineWidth: (increaseContrast ? Theme.ConsoleButton.highContrastBorderWidth : Theme.ConsoleButton.borderWidth) * scale
            ))
            .shadow(color: glowColor, radius: Theme.ConsoleButton.alertGlow * scale)
            .contentShape(shape)
            .fixedSize(horizontal: size != .fullWidth, vertical: true)
    }

    private var paddingH: CGFloat {
        switch size {
        case .regular, .compact, .fullWidth: Theme.ConsoleButton.paddingH
        case .square: Theme.ConsoleButton.paddingV
        }
    }

    private var fontSize: CGFloat {
        size == .compact ? Theme.ConsoleButton.compactFont : Theme.ConsoleButton.font
    }

    private var paddingV: CGFloat {
        size == .compact ? Theme.ConsoleButton.compactPaddingV : Theme.ConsoleButton.paddingV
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
                : Theme.Palette.borderBase.opacity(Theme.ConsoleButton.borderOpacity)
        case .active, .action:
            accent.opacity(increaseContrast ? Theme.Component.highContrastBorderOpacity : Theme.ConsoleButton.accentBorderOpacity)
        case .alerting:
            accent
        }
    }

    private var surfaceOpacity: Double {
        tone == .action ? Theme.ConsoleButton.actionSurfaceOpacity : Theme.ConsoleButton.surfaceOpacity
    }

    private var fillOpacity: Double {
        if isPressed { return Theme.ConsoleButton.pressedFillOpacity }
        switch tone {
        case .plain, .action: return 0
        case .active: return Theme.ConsoleButton.activeFillOpacity
        case .alerting: return Theme.ConsoleButton.alertFillOpacity
        }
    }

    private var glowColor: Color { tone == .alerting ? Theme.Palette.hotGlow : .clear }
}

extension EnvironmentValues {
    /// The layout scale, for pieces (button styles, menu labels) that cannot take it as a parameter. Set by `DashboardView`.
    @Entry var consoleScale: CGFloat = 1
}
