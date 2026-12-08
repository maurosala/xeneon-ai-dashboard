import Foundation

/// Animation periods (seconds), keyframes and event durations of the holographic HUD (Global Constraints,
/// "Animations (hybrid)"): only the ring rotation, the waiting pulse and the ticker move continuously, replayed by
/// Core Animation in the render server (Ruling R10); everything else changes only through a short event transition.
public enum HUDTiming {
    public static let tickRingPeriod: TimeInterval = 24
    public static let segmentRingPeriod: TimeInterval = 40
    public static let pulsePeriod: TimeInterval = 1.8
    public static let tickerPeriod: TimeInterval = 40

    /// Frame rate of the continuous animations (Global Constraints: 20 fps). Core Animation would otherwise replay
    /// them at the display's refresh rate (up to 120 Hz), which costs the window server, not the app.
    public static let framesPerSecond: Float = 20
    /// Keyframes of one pulse period for the render-server animation: enough for a smooth cosine.
    public static let pulseKeyframeCount = 36

    /// Event transitions: a row changing state, a ring value, the detail content, the detail overlay, the group
    /// disclosure.
    public static let eventTransition: TimeInterval = 0.2
    /// The one-shot glow of a newly arrived request row: up in `eventTransition`, then fading out.
    public static let arrivalGlowDuration: TimeInterval = 1.2
    /// A request row that appears is "new" (and glows) only if the request began at most this long ago, so rows
    /// re-created by a layout change or an old request at launch do not flash. Covers the 5 s refresh tick.
    public static let arrivalWindow: TimeInterval = 10

    /// One grid cell, in points before `LayoutMetrics.scale`.
    public static let gridCell: Double = 48
}
