import SwiftUI
import DashboardCore

/// The settings window (spec "Pannello Impostazioni"): the dashboard appearance, the window mode and the providers
/// shown. Changes apply at once. `onWindow` receives the settings window, so the controller can bring it to the front.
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
        }
        .formStyle(.grouped)
        .navigationTitle(Copy.settingsTitle)
        .frame(width: ShellSettings.settingsWidth)
        .fixedSize(horizontal: false, vertical: true)
        .background { WindowAccessor(onWindow: onWindow) }
    }
}
