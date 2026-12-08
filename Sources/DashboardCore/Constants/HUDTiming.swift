import Foundation

/// Animation periods (seconds) and clock settings for the holographic HUD.
public enum HUDTiming {
    public static let tickRingPeriod: TimeInterval = 24
    public static let segmentRingPeriod: TimeInterval = 40
    public static let pulsePeriod: TimeInterval = 1.8
    public static let sweepPeriod: TimeInterval = 7
    public static let gridDriftPeriod: TimeInterval = 30
    public static let scanPeriod: TimeInterval = 6
    public static let tickerPeriod: TimeInterval = 40

    public static let framesPerSecond: Double = 30
    /// Used instead of `framesPerSecond` when the measured CPU stays above the budget.
    public static let fallbackFramesPerSecond: Double = 20
    /// One grid cell, in points before `LayoutMetrics.scale`.
    public static let gridCell: Double = 48
}
