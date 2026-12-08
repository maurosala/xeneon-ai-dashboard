import SwiftUI

extension View {
    /// Glass panel behind the view: tinted border, light gradient fill, soft glow and two luminous corner brackets
    /// (top left, bottom right). `.hot` is for "aspetta te" rows only: warm, brighter, full border; `.ready` is green. Honours
    /// `\.reduceTransparency` (opaque fill) and `\.increaseContrast` (full, thicker border).
    func glassPanel(_ tone: GlassTone = .cool, scale: CGFloat) -> some View {
        modifier(GlassPanel(style: GlassStyle(tone: tone), scale: scale))
    }
}

/// Colors and opacities of one glass panel, derived from its tone.
struct GlassStyle {
    let tint: Color
    let bracket: Color
    let borderOpacity: Double
    let fillStartOpacity: Double
    let fillEndOpacity: Double
    let glowOpacity: Double
    /// Cool panels fade diagonally, hot ones left to right (mockup).
    let fillStart: UnitPoint
    let fillEnd: UnitPoint

    init(tone: GlassTone) {
        switch tone {
        case .hot:
            tint = Theme.Palette.waiting
            bracket = Theme.Palette.hotBracket
            borderOpacity = Theme.Glass.hotBorderOpacity
            fillStartOpacity = Theme.Glass.hotFillStartOpacity
            fillEndOpacity = Theme.Glass.hotFillEndOpacity
            glowOpacity = Theme.Glass.hotGlowOpacity
            fillStart = .leading
            fillEnd = .trailing
        case .cool:
            tint = Theme.Palette.cyan
            bracket = Theme.Palette.bracket
            borderOpacity = Theme.Glass.coolBorderOpacity
            fillStartOpacity = Theme.Glass.coolFillStartOpacity
            fillEndOpacity = Theme.Glass.coolFillEndOpacity
            glowOpacity = Theme.Glass.coolGlowOpacity
            fillStart = .topLeading
            fillEnd = .bottomTrailing
        case .ready:
            tint = Theme.Palette.ready
            bracket = Theme.Palette.ready
            borderOpacity = Theme.Glass.readyBorderOpacity
            fillStartOpacity = Theme.Glass.readyFillStartOpacity
            fillEndOpacity = Theme.Glass.readyFillEndOpacity
            glowOpacity = Theme.Glass.readyGlowOpacity
            fillStart = .leading
            fillEnd = .trailing
        }
    }
}

struct GlassPanel: ViewModifier {
    let style: GlassStyle
    let scale: CGFloat
    @Environment(\.reduceTransparency) private var reduceTransparency
    @Environment(\.increaseContrast) private var increaseContrast

    func body(content: Content) -> some View {
        content
            .background { fill }
            .overlay { border }
            .overlay { brackets }
    }

    private var fill: some View {
        ZStack {
            Rectangle()
                .stroke(style.tint.opacity(style.glowOpacity), lineWidth: Theme.Glass.glowWidth * scale)
                .blur(radius: Theme.Glass.glowBlur * scale)
            if reduceTransparency {
                Rectangle().fill(Theme.Palette.panelSolid)
            }
            Rectangle().fill(LinearGradient(
                colors: [style.tint.opacity(style.fillStartOpacity), style.tint.opacity(style.fillEndOpacity)],
                startPoint: style.fillStart, endPoint: style.fillEnd
            ))
        }
    }

    private var border: some View {
        let opacity = increaseContrast ? Theme.Glass.highContrastBorderOpacity : style.borderOpacity
        let width = increaseContrast ? Theme.Glass.highContrastBorderWidth : Theme.Glass.borderWidth
        return Rectangle().strokeBorder(style.tint.opacity(opacity), lineWidth: width * scale)
    }

    /// Just outside the border, like the mockup's `top: -2px; left: -2px` brackets.
    private var brackets: some View {
        let lineWidth = Theme.Glass.bracketLineWidth * scale
        return CornerBrackets(length: Theme.Glass.bracketLength * scale)
            .stroke(style.bracket, style: StrokeStyle(lineWidth: lineWidth, lineCap: .square))
            .padding(-lineWidth / 2)
            .shadow(color: style.tint, radius: Theme.Glass.bracketGlow * scale)
    }
}

/// Two L-shaped corners: top left and bottom right.
struct CornerBrackets: Shape {
    let length: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + length))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))
        path.move(to: CGPoint(x: rect.maxX - length, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - length))
        return path
    }
}
