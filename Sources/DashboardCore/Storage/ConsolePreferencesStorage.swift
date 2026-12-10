import Foundation

/// Reads and writes `ConsolePreferences` in UserDefaults under `ConsolePreferencesKeys`. Providers are stored as
/// raw-value strings; unknown strings are ignored. A missing key gives the default (all providers visible, supervision
/// on); a stored empty list means no provider is visible.
public struct ConsolePreferencesStorage {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func load() -> ConsolePreferences {
        let visible = defaults.stringArray(forKey: ConsolePreferencesKeys.visibleProviders)
            .map { Set($0.compactMap(Provider.init(rawValue:))) } ?? Set(Provider.allCases)
        let limits = (defaults.dictionary(forKey: ConsolePreferencesKeys.selectedLimit) as? [String: String] ?? [:])
        var selected: [Provider: LimitWindowKind] = [:]
        for (key, value) in limits {
            if let provider = Provider(rawValue: key), let kind = LimitWindowKind(rawValue: value) {
                selected[provider] = kind
            }
        }
        let supervision = defaults.object(forKey: ConsolePreferencesKeys.supervisionEnabled) as? Bool
            ?? ConsolePreferences.defaultSupervisionEnabled
        return ConsolePreferences(visibleProviders: visible, selectedLimit: selected, supervisionEnabled: supervision)
    }

    public func save(_ preferences: ConsolePreferences) {
        defaults.set(preferences.visibleProviders.map(\.rawValue).sorted(), forKey: ConsolePreferencesKeys.visibleProviders)
        defaults.set(
            Dictionary(uniqueKeysWithValues: preferences.selectedLimit.map { ($0.key.rawValue, $0.value.rawValue) }),
            forKey: ConsolePreferencesKeys.selectedLimit
        )
        defaults.set(preferences.supervisionEnabled, forKey: ConsolePreferencesKeys.supervisionEnabled)
    }
}
