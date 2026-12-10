import SwiftUI
import DashboardCore

/// "Window": Edge / Standard / Floating, the same choice as the menu (saved as the preference). Edge needs the
/// Xeneon Edge connected.
struct WindowModePicker: View {
    let controller: AppController

    var body: some View {
        let choice = controller.windowModeChoice
        Picker(Copy.windowSetting, selection: Binding(get: { choice.current }, set: { choice.select($0) })) {
            ForEach(WindowMode.allCases, id: \.self) { mode in
                Text(Copy.windowMode(mode))
                    .tag(mode)
                    .disabled(!choice.isSelectable(mode))
            }
        }
        .pickerStyle(.segmented)
    }
}

/// "Show Claude / Codex / Antigravity": hiding a provider only filters what the dashboard shows.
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

/// "Follow the most urgent session automatically": on, the detail supervises (AUTO); off, it starts on the overview
/// and SHOW MOST URGENT pins without turning AUTO on. Applies at once.
struct SupervisionToggle: View {
    @Bindable var store: ConsolePreferencesStore

    var body: some View {
        Toggle(Copy.supervisionToggle, isOn: $store.supervisionEnabled)
    }
}
