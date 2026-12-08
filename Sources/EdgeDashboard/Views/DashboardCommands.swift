import SwiftUI
import DashboardCore

/// Main-menu commands, so their shortcuts work while a dashboard or settings window is key: a menu bar extra's
/// shortcuts only fire while its menu is open. "Impostazioni…" (⌘,) is already there: SwiftUI adds it for the
/// `Settings` scene.
struct DashboardCommands: Commands {
    let controller: AppController

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button(Copy.fullScreen) { controller.toggleFullScreen() }
                .keyboardShortcut(ShellSettings.fullScreenShortcut)
                .disabled(!DisplayRules.allowsFullScreen(controller.windowMode))
        }
    }
}
