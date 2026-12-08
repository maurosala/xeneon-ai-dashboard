import SwiftUI
import DashboardCore

/// Menu bar items: window mode (Edge, Standard, Flottante), show window, full screen, displays awake, refresh, Anthropic limits toggle and
/// status, settings, quit.
struct MenuBarContent: View {
    let controller: AppController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Section(Copy.windowSetting) {
            ForEach(WindowMode.allCases, id: \.self) { mode in
                Toggle(Copy.windowMode(mode), isOn: modeBinding(mode))
                    .disabled(mode == .edge && !controller.isEdgeConnected)
            }
        }
        Divider()
        Button(Copy.showWindow) { controller.showWindow() }
        Toggle(Copy.fullScreen, isOn: Binding(
            get: { controller.isFullScreen },
            set: { _ in controller.toggleFullScreen() }
        ))
        .keyboardShortcut(ShellSettings.fullScreenShortcut)
        .disabled(!DisplayRules.allowsFullScreen(controller.windowMode))
        Toggle(Copy.keepDisplaysAwake, isOn: Binding(
            get: { controller.keepsDisplaysAwake },
            set: { controller.setKeepsDisplaysAwake($0) }
        ))
        Button(Copy.refreshNow) { controller.refreshNow() }
        Toggle(Copy.anthropicLimitsToggle, isOn: Bindable(controller.usagePoller).isEnabled)
        ForEach(controller.usagePoller.menuStatusLines, id: \.self) { line in
            Text(line).disabled(true)
        }
        Divider()
        Button(Copy.settings) { controller.showSettings { openSettings() } }
            .keyboardShortcut(ShellSettings.settingsShortcut)
        Button(Copy.quit) { NSApp.terminate(nil) }
    }

    /// Checked when `mode` is current; choosing the checked item again keeps it.
    private func modeBinding(_ mode: WindowMode) -> Binding<Bool> {
        Binding(
            get: { controller.windowMode == mode },
            set: { isOn in if isOn { controller.select(mode) } }
        )
    }
}
