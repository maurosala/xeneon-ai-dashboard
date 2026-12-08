import SwiftUI
import DashboardCore

/// The ring's crown of `Theme.Ring.tickCount` radial ticks; `long` picks every `longTickEvery`-th tick (long and
/// brighter) or the others. Drawn in a square of `Theme.Ring.extent` mockup points, scaled to the rect.
struct RingTicks: Shape {
    let long: Bool

    func path(in rect: CGRect) -> Path {
        let unit = rect.width / Theme.Ring.extent
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let inner = Theme.Ring.tickInnerRadius * unit
        let length = (long ? Theme.Ring.longTickLength : Theme.Ring.shortTickLength) * unit
        var path = Path()
        for index in 0..<Theme.Ring.tickCount where (index % Theme.Ring.longTickEvery == 0) == long {
            let angle = Double(index) / Double(Theme.Ring.tickCount) * 2 * .pi
            let direction = CGVector(dx: cos(angle), dy: sin(angle))
            path.move(to: CGPoint(x: center.x + direction.dx * inner, y: center.y + direction.dy * inner))
            path.addLine(to: CGPoint(
                x: center.x + direction.dx * (inner + length), y: center.y + direction.dy * (inner + length)
            ))
        }
        return path
    }
}

/// The ring's `Theme.Ring.segmentCount` short inner arcs, evenly spaced.
struct RingSegments: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / Theme.Ring.extent
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let step = Angle.degrees(HUDPhase.fullTurnDegrees / Double(Theme.Ring.segmentCount))
        var path = Path()
        for index in 0..<Theme.Ring.segmentCount {
            let start = step * Double(index) + .degrees(Theme.Ring.startDegrees + Theme.Ring.segmentStartDegrees)
            // A path of its own per arc, so no connecting line is drawn from the previous one.
            path.addPath(Path { arc in
                arc.addArc(
                    center: center, radius: Theme.Ring.segmentRadius * unit,
                    startAngle: start, endAngle: start + .degrees(Theme.Ring.segmentSweepDegrees), clockwise: false
                )
            })
        }
        return path
    }
}

/// A square standing on its corner: session status and chart legend.
struct Diamond: InsettableShape {
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> Diamond {
        Diamond(inset: inset + amount)
    }

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

/// Equal blocks of `segment` width separated by `gap`, across the rect (the weekly bar).
struct BarSegments: Shape {
    let segment: CGFloat
    let gap: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard segment > 0 else { return path }
        var x = rect.minX
        while x < rect.maxX {
            path.addRect(CGRect(x: x, y: rect.minY, width: min(segment, rect.maxX - x), height: rect.height))
            x += segment + gap
        }
        return path
    }
}

/// Thin horizontal lines every `spacing` points from the top (the chart's guides).
struct HorizontalGuides: Shape {
    let spacing: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard spacing > 0 else { return path }
        var y = rect.minY + spacing
        while y < rect.maxY {
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
            y += spacing
        }
        return path
    }
}
