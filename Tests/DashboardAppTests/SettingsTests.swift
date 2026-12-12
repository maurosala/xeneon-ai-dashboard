import Foundation
import Testing
import DashboardCore
@testable import XeneonAIDashboard

@MainActor
struct SettingsTests {
    @Test func settingsLevelStaysAboveEdgeAndFloatingDashboards() {
        #expect(ShellSettings.settingsWindowLevel(mode: .edge, isFullScreen: false).rawValue
                > ShellSettings.edgeWindowLevel.rawValue)
        #expect(ShellSettings.settingsWindowLevel(mode: .floating, isFullScreen: false).rawValue
                > ShellSettings.floatingWindowLevel.rawValue)
        #expect(ShellSettings.settingsWindowLevel(mode: .window, isFullScreen: false) == ShellSettings.windowLevel)
        #expect(ShellSettings.settingsWindowLevel(mode: .floating, isFullScreen: true) == ShellSettings.windowLevel)
    }

    @Test func settingsControlsWritePreferencesReadByRecreatedStores() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let consoleStorage = ConsolePreferencesStorage(defaults: defaults)
        let appearanceStorage = AppearanceSettingsStorage(defaults: defaults)
        let console = ConsolePreferencesStore(storage: consoleStorage)
        let appearance = AppearanceStore(storage: appearanceStorage)

        console.setVisible(.codex, false)
        console.selectLimit(.weekly)
        console.supervisionEnabled = false
        appearance.background = .translucent
        appearance.opacity = 0.45
        appearance.isBlurred = false
        appearance.animation = .still

        let reopenedConsole = ConsolePreferencesStore(storage: consoleStorage)
        let reopenedAppearance = AppearanceStore(storage: appearanceStorage)
        #expect(!reopenedConsole.isVisible(.codex))
        #expect(reopenedConsole.preferences.selectedLimit == .weekly)
        #expect(!reopenedConsole.supervisionEnabled)
        #expect(reopenedAppearance.background == .translucent)
        #expect(reopenedAppearance.opacity == 0.45)
        #expect(!reopenedAppearance.isBlurred)
        #expect(reopenedAppearance.animation == .still)
    }
}
