import CoreGraphics

/// Look of a glass panel: `.cool` (cyan) for every panel, `.hot` (warm, brighter, full border) only for
/// "aspetta te" rows, the one warm signal of the dashboard.
enum GlassTone {
    case cool
    case hot
}

/// Base sizes of one limit gauge (ring and text beside it), before `LayoutMetrics.scale`.
struct GaugeMetrics: Equatable {
    /// Side of the ring box, the mockup's 190-point SVG viewBox; the tick crown draws slightly outside it.
    let ringBox: CGFloat
    let ringTextGap: CGFloat
    let weekBarWidth: CGFloat
}
