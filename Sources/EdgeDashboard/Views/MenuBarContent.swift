import SwiftUI
import DashboardCore

/// Menu bar items: window mode, show window, displays awake, refresh, Anthropic limits toggle and status, quit.
struct MenuBarContent: View {
    let controller: AppController

    var body: some View {
        Toggle(Copy.modeEdge, isOn: modeBinding(.edge))
            .disabled(!controller.isEdgeConnected)
        Toggle(Copy.modeWindow, isOn: modeBinding(.window))
        Divider()
        Button(Copy.showWindow) { controller.showWindow() }
        Toggle(Copy.keepDisplaysAwake, isOn: Binding(
            get: { controller.keepsDisplaysAwake },
            set: { controller.setKeepsDisplaysAwake($0) }
        ))
        Button(Copy.refreshNow) { controller.refreshNow() }
        Toggle(Copy.anthropicLimitsToggle, isOn: Bindable(controller.usagePoller).isEnabled)
        Text(limitsStatus).disabled(true)
        Divider()
        Button(Copy.quit) { NSApp.terminate(nil) }
    }

    private var limitsStatus: String {
        controller.usagePoller.lastSuccess.map(Copy.anthropicLimitsUpdated(at:)) ?? Copy.anthropicLimitsUnavailable
    }

    /// Checked when `mode` is current; choosing the checked item again keeps it.
    private func modeBinding(_ mode: WindowMode) -> Binding<Bool> {
        Binding(
            get: { controller.windowMode == mode },
            set: { isOn in if isOn { controller.select(mode) } }
        )
    }
}
