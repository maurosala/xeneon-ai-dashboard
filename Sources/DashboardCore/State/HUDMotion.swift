import Foundation

/// What every continuous animation needs to know, set once at the root of the dashboard: whether they run
/// (`AnimationPolicy`), when they last started, and the phase shown while they are paused.
public struct HUDMotion: Equatable, Sendable {
    public var isAnimating: Bool
    /// Phases count from here, so resumed animations start at rest, like the still frame.
    public var startedAt: Date
    /// Shown while paused: `.still` in the app, a fixed frame in the snapshots (the pulse peak).
    public var restingPhase: HUDPhase

    public init(isAnimating: Bool = false, startedAt: Date = .distantPast, restingPhase: HUDPhase = .still) {
        self.isAnimating = isAnimating
        self.startedAt = startedAt
        self.restingPhase = restingPhase
    }

    /// The phase at `date`.
    public func phase(at date: Date) -> HUDPhase {
        isAnimating ? HUDPhase(elapsed: elapsed(at: date)) : restingPhase
    }

    /// How far into the animations `date` is: an animation added later starts this far in, so every element stays
    /// in step with the others.
    public func elapsed(at date: Date) -> TimeInterval {
        max(date.timeIntervalSince(startedAt), 0)
    }
}
