import SwiftUI
import DashboardCore

/// The live dashboard: `DashboardView` driven by the HUD clock, which runs only while `AnimationGate` allows it.
struct DashboardScreen: View {
    let model: DashboardViewModel
    let usagePoller: AnthropicUsagePoller
    let animationGate: AnimationGate

    var body: some View {
        HUDClockView(isAnimating: animationGate.isAnimating, startedAt: animationGate.startedAt) {
            DashboardView(
                state: model.state, now: model.now,
                anthropicUpdatedAt: usagePoller.telemetryUpdatedAt, isImporting: model.isImporting
            )
        }
    }
}
