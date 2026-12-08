import Foundation
import Testing
@testable import DashboardCore

/// A throwaway defaults suite, removed when `body` returns.
private func withSuite(_ body: (UserDefaults) -> Void) throws {
    let name = "EdgeDashboardTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    body(defaults)
}

@Test func missingKeysGiveStandard() throws {
    try withSuite { defaults in
        #expect(AppearanceSettingsStorage(defaults: defaults).load() == .standard)
    }
}

@Test func savedSettingsReadBack() throws {
    try withSuite { defaults in
        let storage = AppearanceSettingsStorage(defaults: defaults)
        let settings = AppearanceSettings(background: .translucent, opacity: 0.45, isBlurred: false, animation: .still)
        storage.save(settings)
        #expect(AppearanceSettingsStorage(defaults: defaults).load() == settings)
        #expect(defaults.string(forKey: AppearanceKeys.background) == "translucent")
        #expect(defaults.string(forKey: AppearanceKeys.animation) == "still")
    }
}

@Test func unknownRawValuesFallBackToDefaults() throws {
    try withSuite { defaults in
        defaults.set("glass", forKey: AppearanceKeys.background)
        defaults.set("bouncy", forKey: AppearanceKeys.animation)
        let loaded = AppearanceSettingsStorage(defaults: defaults).load()
        #expect(loaded.background == AppearanceDefaults.background)
        #expect(loaded.animation == AppearanceDefaults.animation)
    }
}

@Test func storedOpacityIsClamped() throws {
    try withSuite { defaults in
        let storage = AppearanceSettingsStorage(defaults: defaults)
        defaults.set(0.05, forKey: AppearanceKeys.opacity)
        #expect(storage.load().opacity == AppearanceDefaults.opacityRange.lowerBound)
        defaults.set(7.0, forKey: AppearanceKeys.opacity)
        #expect(storage.load().opacity == AppearanceDefaults.opacityRange.upperBound)
    }
}

/// `defaults write` without a type stores strings: numbers and booleans written that way still count.
@Test func stringValuesAreRead() throws {
    try withSuite { defaults in
        defaults.set("0.3", forKey: AppearanceKeys.opacity)
        defaults.set("0", forKey: AppearanceKeys.blur)
        let loaded = AppearanceSettingsStorage(defaults: defaults).load()
        #expect(loaded.opacity == 0.3)
        #expect(!loaded.isBlurred)
    }
}

@Test func corruptOpacityFallsBackToDefault() throws {
    try withSuite { defaults in
        let storage = AppearanceSettingsStorage(defaults: defaults)
        for corrupt in ["nan", "inf", "abc"] {
            defaults.set(corrupt, forKey: AppearanceKeys.opacity)
            #expect(storage.load().opacity == AppearanceDefaults.opacity)
        }
        defaults.set(Data([1, 2]), forKey: AppearanceKeys.opacity)
        #expect(storage.load().opacity == AppearanceDefaults.opacity)
    }
}
