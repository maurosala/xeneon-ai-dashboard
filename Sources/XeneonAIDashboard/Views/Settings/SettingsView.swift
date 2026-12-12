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
                let notifications = controller.requestNotifications
                Toggle(Copy.requestNotifications, isOn: Binding(
                    get: { notifications.isEnabled },
                    set: { notifications.setEnabled($0) }
                ))
                .disabled(!notifications.isAvailable)
                if notifications.isEnabled, notifications.authorization == .denied {
                    Text(Copy.notificationsPermission).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section(Copy.integrationsSection) {
                IntegrationSettingsSection(controller: controller)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Copy.settingsTitle)
        .frame(width: ShellSettings.settingsWidth, height: ShellSettings.settingsHeight)
        .onAppear { controller.requestNotifications.refreshAuthorization() }
        .background { WindowAccessor(onWindow: onWindow) }
    }
}
