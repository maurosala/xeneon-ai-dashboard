import SwiftUI
import DashboardCore

/// The live dashboard: `DashboardView` on the visible providers' state. `AnimationGate` decides, once here, whether
/// the continuous animations run (`\.hudMotion`): the pulse and the ticker, replayed by Core Animation
/// (`MotionLayer`); Room uses a display link for moving characters only. Its base fill follows the appearance settings, shown solid
/// while "Riduci trasparenza" is on; the accessibility options reach the views as `\.reduceTransparency`,
/// `\.increaseContrast` and `\.stopsMotion` (with "Still").
/// The console's controls act through `AppController.consoleActions`.
struct DashboardScreen: View {
    /// The app-lifetime controller, which owns this screen's window: unowned, so the window does not retain it.
    unowned let controller: AppController
    @AppStorage("console.room") private var room = false

    var body: some View {
        let model = controller.viewModel
        let animationGate = controller.animationGate
        let accessibility = animationGate.accessibility
        let shown = controller.appearance.settings.adapted(reduceTransparency: accessibility.reduceTransparency)
        DashboardView(
            state: model.visibleState, preferences: controller.preferences.preferences, now: model.now,
            macName: MacName.current, actions: controller.consoleActions,
            detail: model.detail, detailMode: model.detailMode, attention: model.attention,
            isImporting: model.isImporting, baseFillOpacity: shown.effectiveBaseFillOpacity, room: $room
        )
        .environment(\.hudMotion, HUDMotion(isAnimating: animationGate.isAnimating, startedAt: animationGate.startedAt))
        .environment(\.stopsMotion, !AnimationPolicy.allowsEventTransitions(
            reduceMotion: accessibility.reduceMotion, style: controller.appearance.settings.animation
        ))
        .environment(\.requestHighlights, model.requestHighlights)
        .environment(\.systemLoadMonitor, controller.systemLoad)
        .environment(\.reduceTransparency, accessibility.reduceTransparency)
        .environment(\.increaseContrast, accessibility.increaseContrast)
    }
}
