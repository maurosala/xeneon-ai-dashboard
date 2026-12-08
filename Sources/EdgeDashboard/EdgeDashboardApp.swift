import Foundation
import SwiftUI

@main
struct EdgeDashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // Like the hook CLI: a child (`security`, the original status line) closing its pipe early must not kill
        // the app with SIGPIPE when `ShellCommandRunner` writes to it. Before anything can run one.
        signal(SIGPIPE, SIG_IGN)
        PreviewRenderer.runIfRequested()
    }

    var body: some Scene {
        MenuBarExtra(Copy.appName, systemImage: ShellSettings.menuBarSymbol) {
            MenuBarContent(controller: appDelegate.controller)
        }
        Settings {
            SettingsView(store: appDelegate.controller.appearance) { appDelegate.controller.settingsWindowAppeared($0) }
        }
        .commands { DashboardCommands(controller: appDelegate.controller) }
    }
}
