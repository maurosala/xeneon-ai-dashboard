import Foundation
import DashboardCore

/// The console preferences (visible providers, quota window per card, supervision), saved in UserDefaults
/// (`ConsolePreferencesStorage`). Every change is saved and handed to `onChange`, which applies it to the dashboard
/// at once. Hiding a provider only filters what is shown: collection goes on.
@MainActor
@Observable
final class ConsolePreferencesStore {
    private(set) var preferences: ConsolePreferences {
        didSet {
            guard preferences != oldValue else { return }
            storage.save(preferences)
            onChange?(preferences)
        }
    }

    @ObservationIgnored var onChange: ((ConsolePreferences) -> Void)?
    @ObservationIgnored private let storage: ConsolePreferencesStorage

    init(storage: ConsolePreferencesStorage = ConsolePreferencesStorage(defaults: .standard)) {
        self.storage = storage
        preferences = storage.load()
    }

    var visibleProviders: Set<Provider> { preferences.visibleProviders }

    func isVisible(_ provider: Provider) -> Bool {
        preferences.visibleProviders.contains(provider)
    }

    func setVisible(_ provider: Provider, _ isVisible: Bool) {
        if isVisible {
            preferences.visibleProviders.insert(provider)
        } else {
            preferences.visibleProviders.remove(provider)
        }
    }

    func limit(for provider: Provider) -> LimitWindowKind {
        preferences.limit(for: provider)
    }

    func selectLimit(_ kind: LimitWindowKind, for provider: Provider) {
        preferences.selectedLimit[provider] = kind
    }

    /// "Follow the most urgent session automatically" (the Supervision section).
    var supervisionEnabled: Bool {
        get { preferences.supervisionEnabled }
        set { preferences.supervisionEnabled = newValue }
    }
}
