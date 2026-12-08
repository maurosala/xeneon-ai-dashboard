import CoreGraphics

/// The menu-bar robot (head, two ring eyes, antenna, side ears), drawn as a template image in a top-left origin
/// canvas of `canvas` points. Stroke widths are tuned for the 22 pt menu bar, not scaled from the 512 px sketch.
enum MenuBarIconGeometry {
    static let canvas = CGSize(width: 18, height: 18)
    static let lineWidth: CGFloat = 1.5

    static let head = CGRect(x: 3.25, y: 5.25, width: 11.5, height: 11)
    static let headCornerRadius: CGFloat = 2.75

    /// Only the outer half shows: the inner side runs under the head outline.
    static let leftEar = CGRect(x: 0.75, y: 8.25, width: 3, height: 5)
    static let rightEar = CGRect(x: 14.25, y: 8.25, width: 3, height: 5)
    static let earCornerRadius: CGFloat = 1.25

    static let antennaCenter = CGPoint(x: 9, y: 2.25)
    static let antennaRadius: CGFloat = 1.5
    /// From the bottom of the antenna ring to the top of the head.
    static let antennaStemTop: CGFloat = 3.75

    static let leftEyeCenter = CGPoint(x: 6.75, y: 10.5)
    static let rightEyeCenter = CGPoint(x: 11.25, y: 10.5)
    static let eyeRadius: CGFloat = 1.35
    static let eyeLineWidth: CGFloat = 1.3
}
