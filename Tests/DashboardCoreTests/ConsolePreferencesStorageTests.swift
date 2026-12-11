import Foundation
import Testing
@testable import DashboardCore

@Test func preferencesDefaultAllVisibleAndRoundTrip() throws {
    try withDefaultsSuite { defaults in
        let storage = ConsolePreferencesStorage(defaults: defaults)
        #expect(storage.load() == ConsolePreferences())
        #expect(storage.load().visibleProviders == Set(Provider.allCases))
        #expect(storage.load().selectedLimit == .fiveHour)
        let saved = ConsolePreferences(visibleProviders: [.claude, .antigravity], selectedLimit: .weekly)
        storage.save(saved)
        #expect(ConsolePreferencesStorage(defaults: defaults).load() == saved)
        storage.save(ConsolePreferences(visibleProviders: []))
        #expect(storage.load().visibleProviders.isEmpty)
    }
}

@Test func unknownStoredValuesAreIgnored() throws {
    try withDefaultsSuite { defaults in
        defaults.set(["claude", "mistral"], forKey: ConsolePreferencesKeys.visibleProviders)
        defaults.set("monthly", forKey: ConsolePreferencesKeys.selectedLimit)
        let loaded = ConsolePreferencesStorage(defaults: defaults).load()
        #expect(loaded.visibleProviders == [.claude])
        #expect(loaded.selectedLimit == .fiveHour)
    }
}

/// One window for every card: the ⇄ on the ACCOUNT QUOTA line switches them all. The per-provider choice saved
/// before (a dictionary under the same key) reads as the default.
@Test func quotaWindowIsOneChoiceForAllCards() throws {
    try withDefaultsSuite { defaults in
        defaults.set(["codex": "weekly"], forKey: ConsolePreferencesKeys.selectedLimit)
        let storage = ConsolePreferencesStorage(defaults: defaults)
        #expect(storage.load().selectedLimit == .fiveHour)
        storage.save(ConsolePreferences(selectedLimit: .weekly))
        #expect(defaults.string(forKey: ConsolePreferencesKeys.selectedLimit) == "weekly")
        #expect(ConsolePreferencesStorage(defaults: defaults).load().selectedLimit == .weekly)
    }
}

@Test func supervisionDefaultsOnAndRoundTrips() throws {
    try withDefaultsSuite { defaults in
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
