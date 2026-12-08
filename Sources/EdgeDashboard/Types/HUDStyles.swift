import CoreGraphics

/// Look of a glass panel: `.cool` (cyan) for every panel, `.hot` (warm, brighter, full border) only for
/// "aspetta te" rows, the one warm signal of the dashboard.
enum GlassTone {
    case cool
    case hot
}
