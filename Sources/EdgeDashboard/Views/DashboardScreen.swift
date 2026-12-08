import SwiftUI
import DashboardCore

/// The live dashboard: `DashboardView` on the visible providers' state, driven by the HUD clock, which runs only
/// while `AnimationGate` allows it. Its base fill follows the appearance settings, shown solid while "Riduci
/// trasparenza" is on; the accessibility options reach the views as `\.reduceTransparency` / `\.increaseContrast`.
struct DashboardScreen: View {
    let model: DashboardViewModel
    let usagePoller: AnthropicUsagePoller
    let animationGate: AnimationGate
    let appearance: AppearanceStore

    var body: some View {
        let accessibility = animationGate.accessibility
        let shown = appearance.settings.adapted(reduceTransparency: accessibility.reduceTransparency)
        HUDClockView(isAnimating: animationGate.isAnimating, startedAt: animationGate.startedAt) {
            DashboardView(
                state: model.visibleState, visibleProviders: model.visibleProviders, now: model.now,
                anthropicUpdatedAt: usagePoller.telemetryUpdatedAt, isImporting: model.isImporting,
                baseFillOpacity: shown.effectiveBaseFillOpacity
            )
        }
        .environment(\.reduceTransparency, accessibility.reduceTransparency)
        .environment(\.increaseContrast, accessibility.increaseContrast)
    }
}
