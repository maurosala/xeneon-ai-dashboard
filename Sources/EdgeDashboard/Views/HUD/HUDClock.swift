import SwiftUI
import DashboardCore

extension EnvironmentValues {
    /// Whether the local clocks run, and from when. Set once by `DashboardScreen` from `AnimationGate` (snapshots set
    /// a fixed resting phase instead); paused by default.
    @Entry var hudMotion = HUDMotion()
    /// macOS "Riduci movimento": no event transitions either. Set by `DashboardScreen`.
    @Entry var reducesMotion = false
}

/// A local animation clock: a `TimelineView` around one moving element (ring rotation, waiting pulse, ticker), which
/// hands `content` the phase of each frame. Only `content` is re-evaluated per frame, so it should apply a cheap
/// modifier (rotation, opacity, offset) to a layer built outside the closure. Paused (`hudMotion.isAnimating`
/// false) it does not tick and shows the resting phase.
struct HUDClock<Content: View>: View {
    var framesPerSecond = HUDTiming.framesPerSecond
    @ViewBuilder let content: (HUDPhase) -> Content

    @Environment(\.hudMotion) private var motion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / framesPerSecond, paused: !motion.isAnimating)) { context in
            content(motion.phase(at: context.date))
        }
    }
}
