import AppKit

/// The menu-bar icon: a robot outline drawn in code as a template image, so macOS tints it for light and dark
/// menu bars and keeps it sharp at any scale.
@MainActor
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: MenuBarIconGeometry.canvas, flipped: true) { _ in
            NSColor.black.setStroke()
            outline().stroke()
            eyes().stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()

    /// Head, ears, antenna ring and stem: one path at the outline width.
    private static func outline() -> NSBezierPath {
        typealias G = MenuBarIconGeometry
        let path = NSBezierPath(roundedRect: G.head, xRadius: G.headCornerRadius, yRadius: G.headCornerRadius)
        for ear in [G.leftEar, G.rightEar] {
            path.append(NSBezierPath(roundedRect: ear, xRadius: G.earCornerRadius, yRadius: G.earCornerRadius))
        }
        path.append(circle(center: G.antennaCenter, radius: G.antennaRadius))
        path.move(to: CGPoint(x: G.antennaCenter.x, y: G.antennaStemTop))
        path.line(to: CGPoint(x: G.antennaCenter.x, y: G.head.minY))
        path.lineWidth = G.lineWidth
        return path
    }

    private static func eyes() -> NSBezierPath {
        typealias G = MenuBarIconGeometry
        let path = circle(center: G.leftEyeCenter, radius: G.eyeRadius)
        path.append(circle(center: G.rightEyeCenter, radius: G.eyeRadius))
        path.lineWidth = G.eyeLineWidth
        return path
    }

    private static func circle(center: CGPoint, radius: CGFloat) -> NSBezierPath {
        NSBezierPath(ovalIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}
