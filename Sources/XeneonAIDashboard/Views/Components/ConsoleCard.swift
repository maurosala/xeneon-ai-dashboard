import SwiftUI

/// What a console card is about: a plain card, one carrying a provider colour, or the card the dashboard follows.
enum CardTone {
    case neutral
    case provider(Color)
    case followed(Color)
}

extension View {
    /// Console card behind the view: rounded surface and 1 px border; the followed card is brighter, with a full-colour
    /// border and a glow. Honours `\.reduceTransparency` (opaque surface) and `\.increaseContrast` (denser border and
    /// surface).
    func consoleCard(_ tone: CardTone = .neutral, scale: CGFloat) -> some View {
        modifier(ConsoleCard(tone: tone, scale: scale))
    }
}

struct ConsoleCard: ViewModifier {
    let tone: CardTone
    let scale: CGFloat
    @Environment(\.reduceTransparency) private var reduceTransparency
    @Environment(\.increaseContrast) private var increaseContrast

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Component.cardRadius * scale, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background { surface }
            .overlay { shape.strokeBorder(border, lineWidth: Theme.Component.cardBorderWidth * scale) }
    }

    private var surface: some View {
        ZStack {
            if case .followed(let color) = tone {
                shape
                    .fill(color.opacity(Theme.Component.followedGlowOpacity))
                    .blur(radius: Theme.Component.followedGlowRadius * scale)
            }
            if reduceTransparency {
                shape.fill(Theme.Palette.panelSolid)
            }
            shape.fill(surfaceColor)
        }
    }

    private var isFollowed: Bool {
        if case .followed = tone { true } else { false }
    }

    private var surfaceColor: Color {
        if increaseContrast {
            (isFollowed ? Theme.Palette.cardFollowedBase : Theme.Palette.cardSurfaceBase)
                .opacity(Theme.Component.highContrastSurfaceOpacity)
        } else {
            isFollowed ? Theme.Palette.cardFollowed : Theme.Palette.cardSurface
        }
    }

    private var border: Color {
        switch tone {
        case .neutral:
            increaseContrast
                ? Theme.Palette.borderBase.opacity(Theme.Component.highContrastBorderOpacity) : Theme.Palette.border
        case .provider(let color):
            color.opacity(increaseContrast ? Theme.Component.highContrastBorderOpacity : Theme.Component.stateBorderOpacity)
        case .followed(let color):
            color
        }
    }
}
