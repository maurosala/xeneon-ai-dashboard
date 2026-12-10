import SwiftUI
import DashboardCore

/// The settings window (spec "Pannello Impostazioni"): the dashboard appearance, the window mode, the providers
/// shown, the Anthropic limits (the menu's toggle, with what it allows) and supervision. Changes apply at once. `onWindow` receives the settings window, so the controller can bring it to the front.
struct SettingsView: View {
    let controller: AppController
    let onWindow: @MainActor (NSWindow) -> Void

    var body: some View {
        Form {
            Section(Copy.appearanceSection) {
                AppearanceSettingsSection(store: controller.appearance)
            }
            Section(Copy.windowSetting) {
                WindowModePicker(controller: controller)
            }
            Section(Copy.providersSection) {
                ProviderVisibilityToggles(store: controller.preferences)
            }
            Section(Copy.anthropicSection) {
                Toggle(Copy.anthropicLimitsToggle, isOn: Bindable(controller.usagePoller).isEnabled)
                Text(Copy.anthropicRenewalNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section(Copy.supervisionSection) {
                SupervisionToggle(store: controller.preferences)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Copy.settingsTitle)
        .frame(width: ShellSettings.settingsWidth)
        .fixedSize(horizontal: false, vertical: true)
        .background { WindowAccessor(onWindow: onWindow) }
    }
}
