import SwiftUI
import DashboardCore

/// The live dashboard: `DashboardView` driven by the HUD clock, which runs only while `AnimationGate` allows it,
/// with its base fill at the opacity of the appearance settings.
struct DashboardScreen: View {
    let model: DashboardViewModel
    let usagePoller: AnthropicUsagePoller
    let animationGate: AnimationGate
    let appearance: AppearanceStore

    var body: some View {
        HUDClockView(isAnimating: animationGate.isAnimating, startedAt: animationGate.startedAt) {
            DashboardView(
                state: model.state, now: model.now,
                anthropicUpdatedAt: usagePoller.telemetryUpdatedAt, isImporting: model.isImporting,
                baseFillOpacity: appearance.settings.effectiveBaseFillOpacity
            )
        }
    }
}
