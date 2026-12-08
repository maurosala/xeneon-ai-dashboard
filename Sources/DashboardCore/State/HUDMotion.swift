import Foundation

/// What every local animation clock needs to know, set once at the root of the dashboard: whether the clocks run
/// (`AnimationPolicy`), when they last started, and the phase shown while they are paused.
public struct HUDMotion: Equatable, Sendable {
    public var isAnimating: Bool
    /// Phases count from here, so a resumed clock starts at rest, like the still frame.
    public var startedAt: Date
    /// Shown while paused: `.still` in the app, a fixed frame in the snapshots (the pulse peak).
    public var restingPhase: HUDPhase

    public init(isAnimating: Bool = false, startedAt: Date = .distantPast, restingPhase: HUDPhase = .still) {
        self.isAnimating = isAnimating
        self.startedAt = startedAt
        self.restingPhase = restingPhase
    }

    /// The phase of a clock frame at `date`.
    public func phase(at date: Date) -> HUDPhase {
        isAnimating ? HUDPhase(elapsed: date.timeIntervalSince(startedAt)) : restingPhase
    }
}
