import SwiftUI
import DashboardCore

extension EnvironmentValues {
    /// Where every HUD animation stands. `.still` (phase 0) outside a running `HUDClockView`: previews, paused clock.
    @Entry var hudPhase: HUDPhase = .still
}

/// The one animation clock of the dashboard: a `TimelineView` at the root that publishes `\.hudPhase` to its
/// content. Paused, it does not tick at all and the phase stays `.still`.
///
/// `content` is built once by the caller and only re-wrapped each frame, so only views that read `\.hudPhase`
/// are re-evaluated per frame.
///
/// Runs at `HUDTiming.fallbackFramesPerSecond` (20 fps): at 30 fps the release build measured about 20% CPU with
/// the window visible, over the 5% budget (fix-wave report, 2026-12-08).
struct HUDClockView<Content: View>: View {
    let isAnimating: Bool
    /// Elapsed time counts from here (`AnimationGate.startedAt`), so a resumed clock starts at rest like the still frame.
    let startedAt: Date
    let framesPerSecond: Double
    let content: Content

    init(isAnimating: Bool, startedAt: Date, framesPerSecond: Double = HUDTiming.fallbackFramesPerSecond,
         @ViewBuilder content: () -> Content) {
        self.isAnimating = isAnimating
        self.startedAt = startedAt
        self.framesPerSecond = framesPerSecond
        self.content = content()
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / framesPerSecond, paused: !isAnimating)) { context in
            content.environment(\.hudPhase, phase(at: context.date))
        }
    }

    private func phase(at date: Date) -> HUDPhase {
        isAnimating ? HUDPhase(elapsed: date.timeIntervalSince(startedAt)) : .still
    }
}
