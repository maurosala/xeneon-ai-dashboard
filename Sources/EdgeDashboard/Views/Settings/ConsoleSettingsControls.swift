import SwiftUI
import DashboardCore

/// "Finestra": Edge / Standard / Flottante, the same choice as the menu (saved as the preference). Edge needs the
/// Xeneon Edge connected.
struct WindowModePicker: View {
    let controller: AppController

    var body: some View {
        Picker(Copy.windowSetting, selection: Binding(get: { controller.windowMode }, set: { controller.select($0) })) {
            ForEach(WindowMode.allCases, id: \.self) { mode in
                Text(Copy.windowMode(mode))
                    .tag(mode)
                    .disabled(mode == .edge && !controller.isEdgeConnected)
            }
        }
        .pickerStyle(.segmented)
    }
}

/// "Mostra Claude / Codex / Antigravity": hiding a provider only filters what the dashboard shows.
struct ProviderVisibilityToggles: View {
    let store: ConsolePreferencesStore

    var body: some View {
        ForEach(Provider.allCases, id: \.self) { provider in
            Toggle(Copy.showProvider(provider), isOn: Binding(
                get: { store.isVisible(provider) },
                set: { store.setVisible(provider, $0) }
            ))
        }
    }
}
