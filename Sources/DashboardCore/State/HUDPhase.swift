import Foundation

/// Every animated quantity of the HUD as a pure function of elapsed time.
public struct HUDPhase: Equatable, Sendable {
    /// One full turn, for the rotations here and the ring geometry of the app.
    public static let fullTurnDegrees: Double = 360

    public let elapsed: TimeInterval

    public init(elapsed: TimeInterval) { self.elapsed = elapsed }

    public static let still = HUDPhase(elapsed: 0)

    /// The still frame: the clock is paused (or a preview). Effects that only make sense in motion hide.
    public var isAtRest: Bool { elapsed == 0 }

    public var tickRotationDegrees: Double { cycle(HUDTiming.tickRingPeriod) * Self.fullTurnDegrees }
    public var segmentRotationDegrees: Double { -cycle(HUDTiming.segmentRingPeriod) * Self.fullTurnDegrees }
    /// 0 at rest, 1 at mid period.
    public var pulse: Double { (1 - cos(cycle(HUDTiming.pulsePeriod) * 2 * .pi)) / 2 }
    /// 0 → 1 → 0 over one period.
    public var sweepFraction: Double { 1 - abs(2 * cycle(HUDTiming.sweepPeriod) - 1) }
    public var gridOffsetFraction: Double { cycle(HUDTiming.gridDriftPeriod) }
    public var scanFraction: Double { cycle(HUDTiming.scanPeriod) }
    public var tickerFraction: Double { cycle(HUDTiming.tickerPeriod) }

    /// Position inside `period`, in 0..<1.
    private func cycle(_ period: TimeInterval) -> Double {
        let remainder = elapsed.truncatingRemainder(dividingBy: period)
        return (remainder < 0 ? remainder + period : remainder) / period
    }
}
