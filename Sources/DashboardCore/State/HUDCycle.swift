import Foundation

/// The console's continuous motions, as one period of a curve that a render-server animation replays forever
/// (Ruling R10: Core Animation drives them, SwiftUI never ticks). Values follow `HUDPhase`: 0…1 for the pulse and the
/// ticker.
public enum HUDCycle: Sendable, CaseIterable {
    case pulse
    case ticker

    public var period: TimeInterval {
        switch self {
        case .pulse: HUDTiming.pulsePeriod
        case .ticker: HUDTiming.tickerPeriod
        }
    }

    /// The value at `phase`, as the still frame and the snapshots show it.
    public func value(at phase: HUDPhase) -> Double {
        switch self {
        case .pulse: phase.pulse
        case .ticker: phase.tickerFraction
        }
    }

    /// One period from elapsed 0, as `keyframeCount + 1` evenly spaced values, unwrapped so that the last one ends
    /// the period instead of jumping back (the ticker ends at 1). Replayed with linear interpolation the cycle
    /// loops seamlessly: the end equals the start up to a whole copy.
    public var keyframes: [Double] {
        let count = keyframeCount
        return (0...count).map { step in unwrappedValue(at: period * Double(step) / Double(count)) }
    }

    /// Linear motions need only their ends; the pulse is sampled finely enough to follow its cosine.
    public var keyframeCount: Int {
        self == .pulse ? HUDTiming.pulseKeyframeCount : 1
    }

    private func unwrappedValue(at elapsed: TimeInterval) -> Double {
        let fraction = elapsed / period
        switch self {
        case .pulse: return HUDPhase(elapsed: elapsed).pulse
        case .ticker: return fraction
        }
    }
}
