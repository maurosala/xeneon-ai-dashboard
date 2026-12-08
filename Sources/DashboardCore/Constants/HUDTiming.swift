import Foundation

/// Animation periods (seconds), clock rates and event durations of the holographic HUD (Global Constraints,
/// "Animations (hybrid)"): only the ring rotation, the waiting pulse and the ticker move continuously, each on its
/// own clock; everything else changes only through a short event transition.
public enum HUDTiming {
    public static let tickRingPeriod: TimeInterval = 24
    public static let segmentRingPeriod: TimeInterval = 40
    public static let pulsePeriod: TimeInterval = 1.8
    public static let tickerPeriod: TimeInterval = 40

    /// Rate of every local animation clock (pulse, ticker).
    public static let framesPerSecond: Double = 20
    /// Rate of the ring rotation clock. The rings turn slowly (a tick every 24 s, segments every 40 s), so 10 fps
    /// looks the same; lowered from 20 after the release build measured above the 5% CPU budget (Task 8 report).
    public static let ringFramesPerSecond: Double = 10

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
