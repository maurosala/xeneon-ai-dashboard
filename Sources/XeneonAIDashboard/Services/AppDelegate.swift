import AppKit

/// App lifecycle: menu-bar only (no Dock icon), keeps running with no window, cleans up at exit.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = AppController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        FontRegistry.registerBundledFonts()
        controller.start()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controller.requestNotifications.refreshAuthorization()
    }

    /// Terminates once the quota services are shut down (`AppController.prepareToQuit`: the Codex app-server closed,
    /// bounded by its close sequence, and any `agy` read killed): `applicationWillTerminate` comes too late to await
    /// them, the process would exit first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await controller.prepareToQuit()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.stop()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
