import SwiftUI

@main
struct EdgeDashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        PreviewRenderer.runIfRequested()
    }

    var body: some Scene {
        MenuBarExtra(Copy.appName, systemImage: ShellSettings.menuBarSymbol) {
            MenuBarContent(controller: appDelegate.controller)
        }
    }
}
