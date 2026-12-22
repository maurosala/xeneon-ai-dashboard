import SwiftUI
import DashboardCore

enum RoomAvatar {
    case fox, bot, pilot

    init(provider: Provider) {
        switch provider {
        case .claude: self = .fox
        case .codex: self = .bot
        case .antigravity: self = .pilot
        }
    }
}

/// Vector artwork on a 160 × 90 artboard. Feet, arms and the companion
/// follow the distance travelled so their gait stops with the character.
struct RoomSprite: View, Equatable {
    let provider: Provider
    let dog: Bool
    let step: Double

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / 160, size.height / 90)
            context.translateBy(x: (size.width - 160 * scale) / 2, y: (size.height - 90 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            var art = CharacterArt(ctx: context, tint: Theme.Palette.provider(provider), step: step)
            art.draw(RoomAvatar(provider: provider), dog: dog)
        }
        .accessibilityHidden(true)
    }
}

private struct CharacterArt {
    var ctx: GraphicsContext
    let tint: Color
    let step: Double
    let ink = Color(hex: 0x091626)
    let pearl = Color(hex: 0xEAF5FF)
    let steel = Color(hex: 0x7794B0)
    let ice = Theme.Palette.ice

    func paint(_ path: Path, _ top: Color, _ bottom: Color? = nil, rim: CGFloat = 0) {
        let bounds = path.boundingRect
        if let bottom {
            ctx.fill(path, with: .linearGradient(Gradient(colors: [top, bottom]),
                startPoint: CGPoint(x: bounds.midX, y: bounds.minY),
                endPoint: CGPoint(x: bounds.midX, y: bounds.maxY)))
        } else { ctx.fill(path, with: .color(top)) }
        if rim > 0 { ctx.stroke(path, with: .color(ink), lineWidth: rim) }
    }

    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ a: Color, _ b: Color? = nil, rim: CGFloat = 0) {
        paint(Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h)), a, b, rim: rim)
    }

    func panel(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat,
               _ a: Color, _ b: Color? = nil, rim: CGFloat = 0) {
        paint(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), a, b, rim: rim)
    }

    func line(_ x: CGFloat, _ y: CGFloat, _ cx: CGFloat, _ cy: CGFloat, _ endX: CGFloat, _ endY: CGFloat,
              _ color: Color, _ width: CGFloat) {
        var path = Path()
        path.move(to: CGPoint(x: x, y: y))
        path.addQuadCurve(to: CGPoint(x: endX, y: endY), control: CGPoint(x: cx, y: cy))
        ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    mutating func draw(_ kind: RoomAvatar, dog: Bool) {
        oval(50, 79, 60, 10, .black.opacity(0.52))
        oval(59, 80, 42, 6, tint.opacity(0.27))
        if dog { companion() }
        let shell = kind == .pilot ? pearl : tint
        let shade = kind == .pilot ? steel : tint.mix(with: ink, by: 0.48)
        if kind == .fox {
            line(70, 70, 41, 79, 42, 48 + step * 3, ink, 17)
            line(70, 70, 41, 79, 42, 48 + step * 3, tint, 14)
            line(43, 56 + step * 3, 42, 52 + step * 3, 42, 48 + step * 3, pearl, 13)
        }
        for sign: CGFloat in [-1, 1] {
            let foot = 80 + sign * (9 + step * 3)
            let lift = max(0, sign * step) * 5
            line(80 + sign * 7, 67, foot, 73, foot, 79 - lift, ink, 11)
            panel(foot - 6, 74 - lift, 15, 10, 5, shell, shade, rim: 1.6)
            panel(foot - 4, 80 - lift, 12, 2, 1, pearl)
        }
        ctx.translateBy(x: 0, y: -abs(step) * 2)
        for sign: CGFloat in [-1, 1] {
            let hand = 80 + sign * (19 - 3 * step)
            line(80 + sign * 12, 53, hand, 57, hand, 65, ink, 12)
            line(80 + sign * 12, 53, hand, 57, hand, 65, shell, 9)
            oval(hand - 5, 62, 10, 10, pearl, steel, rim: 1.3)
        }
        panel(65, 45, 30, 29, 11, shell, shade, rim: 2)
        panel(69, 51, 22, 4, 2, ink)
        if kind == .fox {
            oval(72, 53, 16, 18, pearl, .white.opacity(0.6))
            line(66, 51, 80, 58, 94, 51, ink, 6)
            oval(78, 53, 6, 6, ice, tint)
            fox()
        } else {
            panel(71, 56, 18, 12, 4, ink)
            panel(74, 59, 12, 3, 1.5, kind == .pilot ? tint : ice)
            for x: CGFloat in [75, 79, 83] { oval(x, 64, 2, 2, pearl) }
            if kind == .bot { robot() } else { pilot() }
        }
    }

    mutating func fox() {
        for side in 0...1 {
            let saved = ctx
            if side == 1 { ctx.translateBy(x: 160, y: 0); ctx.scaleBy(x: -1, y: 1) }
            let ear = Path { p in
                p.move(to: CGPoint(x: 54, y: 29))
                p.addQuadCurve(to: CGPoint(x: 55, y: 4), control: CGPoint(x: 50, y: 0))
                p.addQuadCurve(to: CGPoint(x: 73, y: 17), control: CGPoint(x: 64, y: 6))
                p.closeSubpath()
            }
            paint(ear, tint, tint.mix(with: ink, by: 0.3), rim: 1.8)
            line(58, 11, 58, 16, 61, 20, ink.opacity(0.7), 5)
            ctx = saved
        }
        let face = Path { p in
            p.move(to: CGPoint(x: 49, y: 37))
            p.addCurve(to: CGPoint(x: 111, y: 37), control1: CGPoint(x: 57, y: 4), control2: CGPoint(x: 103, y: 4))
            p.addQuadCurve(to: CGPoint(x: 49, y: 37), control: CGPoint(x: 80, y: 67))
        }
        paint(face, tint.mix(with: .white, by: 0.24), tint, rim: 2)
        for x: CGFloat in [56, 78] {
            oval(x, 32, 26, 15, pearl)
            oval(x + 10, 26, 7, 10, ink)
            oval(x + 13, 27, 2.5, 3, .white)
        }
        oval(72, 36, 20, 13, pearl)
        oval(78, 36, 9, 6, ink)
        line(79, 43, 82, 47, 86, 43, ink, 1.4)
    }

    func robot() {
        line(80, 15, 80, 10, 80, 7, steel, 3)
        oval(75, 2, 10, 10, pearl, tint, rim: 1.4)
        panel(46, 24, 68, 18, 7, pearl, steel, rim: 2)
        panel(51, 13, 58, 38, 15, tint.mix(with: .white, by: 0.4), tint, rim: 2)
        panel(55, 18, 50, 28, 12, Color(hex: 0x273753), ink, rim: 1.4)
        line(62, 23, 72, 19, 84, 22, pearl.opacity(0.32), 2)
        for x: CGFloat in [67, 88] {
            panel(x - 2, 25, 10, 15, 5, ice.opacity(0.16))
            panel(x, 26, 6, 12, 3, .white, ice)
        }
        line(78, 38, 81, 41, 84, 38, ice, 1.6)
    }

    func pilot() {
        oval(52, 4, 56, 49, .white, steel, rim: 2)
        for x: CGFloat in [49, 101] { panel(x, 22, 10, 20, 5, tint, steel, rim: 1.8) }
        panel(56, 14, 48, 34, 16, ink, tint, rim: 2)
        panel(59, 17, 42, 27, 13, tint.opacity(0.75), ink)
        line(63, 26, 67, 18, 80, 20, pearl.opacity(0.85), 3)
        line(91, 40, 96, 38, 97, 34, ice, 2)
        oval(86, 23, 3, 3, pearl)
        oval(91, 29, 2, 2, pearl)
        panel(74, 8, 12, 3, 1.5, tint)
    }

    // The base pose walks right. The entire sprite flips when walking left.
    func companion() {
        oval(110, 81, 43, 6, .black.opacity(0.48))
        line(122, 71, 111, 69, 113 - step * 2, 60, pearl, 5)
        for x: CGFloat in [118, 133] {
            panel(x + (x == 118 ? step : -step) * 2, 74, 6, 10, 3, pearl, steel)
        }
        oval(117, 65, 27, 15, pearl, steel, rim: 1.2)
        line(99 - 3 * step, 65 - abs(step) * 2, 115, 77, 135, 67, ink, 2.8)
        line(99 - 3 * step, 65 - abs(step) * 2, 115, 77, 135, 67, pearl, 1.5)
        panel(132, 65, 16, 6, 3, tint)
        oval(130, 50, 22, 18, pearl, .white, rim: 1.2)
        oval(128, 51, 9, 15, tint, ink)
        oval(142, 59, 13, 8, pearl)
        oval(150, 59, 5, 4, ink)
        oval(142, 55, 4, 5, ink)
        oval(144, 56, 1.5, 1.5, .white)
    }
}

struct RoomBackdrop: View, Equatable {
    let field: RoomField
    let open: Bool

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, wall = field.wall
            let cyan = Theme.Palette.cyan
            let dark = Theme.Palette.bar
            func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color) {
                ctx.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
            }
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x1B343B), Color(hex: 0x101B20), dark]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
            var grid = Path()
            let step = max(24, 68 * field.scale)
            for x in stride(from: w / 2, through: w + step, by: step) {
                for sign: CGFloat in [-1, 1] {
                    let dx = (x - w / 2) * sign
                    grid.move(to: CGPoint(x: w / 2 + dx, y: wall))
                    grid.addLine(to: CGPoint(x: w / 2 + dx * 1.65, y: h))
                }
            }
            var y = wall, pitch = step * 0.45
            while y < h {
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: w, y: y))
                y += pitch
                pitch *= 1.12
            }
            ctx.stroke(grid, with: .color(cyan.opacity(0.12)), lineWidth: 0.8)
            rect(0, 0, w, wall, dark)
            guard w > 0, h > 0, wall > 0 else { return }
            // Matching rack banks frame the observation window across the back wall.
            let count = min(3, Int(w / (wall * 4.6)))
            let bay = min(w * 0.29 / CGFloat(max(1, count)), wall * 1.85)
            let bank = CGFloat(count) * bay
            for index in 0..<(count * 2) {
                let x = index < count ? CGFloat(index) * bay : w - CGFloat(index - count + 1) * bay
                rect(x + 4, 5, bay - 8, wall * 0.82, Theme.Palette.panelSolid)
                rect(x + 8, wall * 0.16, bay - 16, wall * 0.54, dark)
                // Recessed server racks with vent slats and small status lamps.
                for row in 0..<3 {
                    let top = wall * (0.2 + 0.17 * CGFloat(row))
                    rect(x + 12, top, bay - 24, wall * 0.13, Color(hex: 0x16292F))
                    for light in 0..<3 {
                        let lit = (Int(x) + row + light) % 3 == 0
                        rect(x + 15 + CGFloat(light) * bay * 0.055, top + wall * 0.045,
                             bay * 0.028, wall * 0.04, cyan.opacity(lit ? 0.82 : 0.19))
                    }
                    for vent in 0..<10 {
                        rect(x + bay * (0.39 + 0.043 * CGFloat(vent)), top + wall * 0.025,
                             bay * 0.023, wall * 0.08, dark)
                    }
                }
                rect(x + bay * 0.3, 3, bay * 0.4, 2, Theme.Palette.ice.opacity(0.7))
            }
            let glass = CGRect(x: bank + 5, y: wall * 0.065, width: w - 2 * bank - 10, height: wall * 0.81)
            if glass.width > 0 { observationWindow(&ctx, glass) }
            rect(0, wall - 3, w, 2, cyan.opacity(0.42))
            sideDoor(&ctx)
        }
    }
}

private extension RoomBackdrop {
    func observationWindow(_ context: inout GraphicsContext, _ frame: CGRect) {
        let h = frame.height
        let glass = Path(roundedRect: frame, cornerRadius: h * 0.12)
        context.drawLayer { sky in
            sky.clip(to: glass)
            sky.translateBy(x: frame.minX, y: frame.minY)
            let width = frame.width
            let pane = Path(CGRect(x: 0, y: 0, width: width, height: h))
            let colors = [0x070E1C, 0x11283D, 0x216174].map { Color(hex: $0) }
            sky.fill(pane, with: .linearGradient(Gradient(colors: colors), startPoint: .zero,
                                                  endPoint: CGPoint(x: 0, y: h)))
            // Deterministic stars stay fixed when the door opens or closes.
            for i in 1...max(1, Int(width / 5)) {
                let x = width * (Double(i) * 0.618034).truncatingRemainder(dividingBy: 1)
                let y = h * (sin(Double(i) * 71.71) + 1) * 0.46
                let diameter = max(0.7, h * (i % 9 == 0 ? 0.024 : 0.012))
                let star = CGRect(x: x, y: y, width: diameter, height: diameter)
                sky.fill(Path(ellipseIn: star), with: .color(.white.opacity(i % 3 == 0 ? 0.82 : 0.45)))
            }
            let moon = CGRect(x: width * 0.71 - h * 0.19, y: h * 0.12, width: h * 0.38, height: h * 0.38)
            sky.fill(Path(ellipseIn: moon), with: .radialGradient(
                Gradient(colors: [Color(hex: 0x142C44), Color(hex: 0x324C70), Theme.Palette.ice]),
                center: CGPoint(x: moon.midX + h * 0.07, y: moon.midY - h * 0.04),
                startRadius: h * 0.08, endRadius: h * 0.27))
            var horizon = Path()
            horizon.move(to: CGPoint(x: -1, y: h * 1.16))
            horizon.addQuadCurve(to: CGPoint(x: width + 1, y: h * 1.24),
                                 control: CGPoint(x: width * 0.4, y: -h * 0.14))
            sky.stroke(horizon, with: .color(Theme.Palette.cyan.opacity(0.14)), lineWidth: h * 0.18)
            sky.stroke(horizon, with: .color(Theme.Palette.ice.opacity(0.9)), lineWidth: h * 0.055)
            sky.fill(horizon, with: .linearGradient(Gradient(colors: [Color(hex: 0x3DADCA), Color(hex: 0x132A44),
                Color(hex: 0x07121F)]), startPoint: CGPoint(x: 0, y: h * 0.51), endPoint: CGPoint(x: 0, y: h)))
            if width > h * 4 {
                for fraction in [0.19, 0.81] {
                    let x = width * fraction
                    sky.fill(Path(CGRect(x: x - h * 0.045, y: 0, width: h * 0.09, height: h)),
                             with: .color(Theme.Palette.bar))
                }
            }
        }
        context.stroke(glass, with: .color(Theme.Palette.ice.opacity(0.35)), lineWidth: 1)
    }

    func sideDoor(_ ctx: inout GraphicsContext) {
        let d = field.doorway
        let rail = field.side
        let x = field.size.width - rail
        let mid = field.door
        let accent = open ? Theme.Palette.ready : Theme.Palette.cyan
        let wall = CGRect(x: x, y: field.wall, width: rail, height: field.size.height - field.wall)
        ctx.fill(Path(wall), with: .linearGradient(Gradient(colors: [Theme.Palette.bar, Color(hex: 0x203138),
            Theme.Palette.bar]), startPoint: wall.origin, endPoint: CGPoint(x: wall.maxX, y: wall.minY)))
        for y in [wall.minY, d.maxY] {
            let end = y == wall.minY ? d.minY : wall.maxY
            ctx.fill(Path(CGRect(x: x, y: y, width: 2, height: end - y)), with: .color(accent.opacity(0.45)))
            for i in 1...3 {
                let yy = y + (end - y) * 0.25 * CGFloat(i)
                ctx.fill(Path(CGRect(x: x + rail * 0.24, y: yy, width: rail * 0.52, height: 2)),
                         with: .color(Theme.Palette.bar))
            }
        }
        let portal = Path(roundedRect: d, cornerRadius: rail * 0.1)
        ctx.fill(portal, with: .color(Theme.Palette.bar))
        ctx.stroke(portal, with: .color(accent.opacity(0.22)), lineWidth: rail * 0.08)
        ctx.stroke(portal, with: .color(accent), lineWidth: max(1, rail * 0.018))
        let font = Font.system(size: rail * 0.17, weight: .bold, design: .monospaced)
        ctx.draw(Text("EXIT").font(font).foregroundColor(accent),
                 at: CGPoint(x: mid.x, y: d.minY + rail * 0.15))
        guard !open else { return }
        let opening = field.opening
        for x0 in [opening.minX, mid.x + 1] {
            let leaf = CGRect(x: x0, y: opening.minY, width: opening.width / 2 - 1, height: opening.height)
            ctx.fill(Path(roundedRect: leaf, cornerRadius: rail * 0.035), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x354D58), Color(hex: 0x192A32)]),
                startPoint: leaf.origin, endPoint: CGPoint(x: x0, y: leaf.maxY)))
        }
        for i in 0..<2 {
            let cx = mid.x + (CGFloat(i) - 0.5) * rail * 0.16
            var arrow = Path()
            arrow.move(to: CGPoint(x: cx - rail * 0.05, y: opening.midY - rail * 0.11))
            arrow.addLine(to: CGPoint(x: cx + rail * 0.05, y: opening.midY))
            arrow.addLine(to: CGPoint(x: cx - rail * 0.05, y: opening.midY + rail * 0.11))
            ctx.stroke(arrow, with: .color(accent), style: StrokeStyle(lineWidth: rail * 0.036, lineJoin: .round))
        }
    }
}
