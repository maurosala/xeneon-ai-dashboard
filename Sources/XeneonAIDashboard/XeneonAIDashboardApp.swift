import Foundation
import SwiftUI

@main
struct XeneonAIDashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // Like the hook CLI: a child (`security`, the original status line) closing its pipe early must not kill
        // the app with SIGPIPE when `ShellCommandRunner` writes to it. Before anything can run one.
        signal(SIGPIPE, SIG_IGN)
        PreviewRenderer.runIfRequested()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(controller: appDelegate.controller)
        } label: {
            Image(nsImage: MenuBarIcon.image)
                .accessibilityLabel(Copy.appName)
        }
        Settings {
            SettingsView(controller: appDelegate.controller) { appDelegate.controller.settingsWindowAppeared($0) }
        }
        .commands { DashboardCommands(controller: appDelegate.controller) }
    }
}
