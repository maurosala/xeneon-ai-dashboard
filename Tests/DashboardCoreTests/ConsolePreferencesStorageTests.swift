import Foundation
import Testing
@testable import DashboardCore

private func withSuite(_ body: (UserDefaults) -> Void) throws {
    let name = "EdgeDashboardTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    body(defaults)
}

@Test func preferencesDefaultAllVisibleAndRoundTrip() throws {
    try withSuite { defaults in
        let storage = ConsolePreferencesStorage(defaults: defaults)
        #expect(storage.load() == ConsolePreferences())
        #expect(storage.load().visibleProviders == Set(Provider.allCases))
        #expect(storage.load().limit(for: .claude) == .fiveHour)
        let saved = ConsolePreferences(visibleProviders: [.claude, .antigravity], selectedLimit: [.codex: .weekly])
        storage.save(saved)
        #expect(ConsolePreferencesStorage(defaults: defaults).load() == saved)
        storage.save(ConsolePreferences(visibleProviders: []))
        #expect(storage.load().visibleProviders.isEmpty)
    }
}

@Test func unknownStoredValuesAreIgnored() throws {
    try withSuite { defaults in
        defaults.set(["claude", "mistral"], forKey: ConsolePreferencesKeys.visibleProviders)
        defaults.set(["codex": "weekly", "mistral": "weekly", "claude": "monthly"], forKey: ConsolePreferencesKeys.selectedLimit)
        let loaded = ConsolePreferencesStorage(defaults: defaults).load()
        #expect(loaded.visibleProviders == [.claude])
        #expect(loaded.selectedLimit == [.codex: .weekly])
    }
}

@Test func supervisionDefaultsOnAndRoundTrips() throws {
    try withSuite { defaults in
        let storage = ConsolePreferencesStorage(defaults: defaults)
        #expect(storage.load().supervisionEnabled, "a missing key means AUTO on")
        #expect(ConsolePreferences().supervisionEnabled)
        storage.save(ConsolePreferences(supervisionEnabled: false))
        #expect(defaults.object(forKey: ConsolePreferencesKeys.supervisionEnabled) as? Bool == false)
        #expect(ConsolePreferencesStorage(defaults: defaults).load().supervisionEnabled == false)
        storage.save(ConsolePreferences(supervisionEnabled: true))
        #expect(storage.load().supervisionEnabled)
    }
}
