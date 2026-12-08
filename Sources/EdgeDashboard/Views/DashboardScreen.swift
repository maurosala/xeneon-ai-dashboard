import SwiftUI
import DashboardCore

/// The live dashboard: `DashboardView` on the visible providers' state, driven by the HUD clock, which runs only
/// while `AnimationGate` allows it. Its base fill follows the appearance settings, shown solid while "Riduci
/// trasparenza" is on; the accessibility options reach the views as `\.reduceTransparency` / `\.increaseContrast`.
/// The console's controls act through `AppController.consoleActions`.
struct DashboardScreen: View {
    /// The app-lifetime controller, which owns this screen's window: unowned, so the window does not retain it.
    unowned let controller: AppController

    var body: some View {
        let model = controller.viewModel
        let animationGate = controller.animationGate
        let accessibility = animationGate.accessibility
        let shown = controller.appearance.settings.adapted(reduceTransparency: accessibility.reduceTransparency)
        HUDClockView(isAnimating: animationGate.isAnimating, startedAt: animationGate.startedAt) {
            DashboardView(
                state: model.visibleState, preferences: controller.preferences.preferences, now: model.now,
                macName: MacName.current, actions: controller.consoleActions,
                detail: model.detail, detailMode: model.detailMode,
                anthropicUpdatedAt: controller.usagePoller.telemetryUpdatedAt, isImporting: model.isImporting,
                baseFillOpacity: shown.effectiveBaseFillOpacity
            )
        }
        .environment(\.reduceTransparency, accessibility.reduceTransparency)
        .environment(\.increaseContrast, accessibility.increaseContrast)
    }
}
