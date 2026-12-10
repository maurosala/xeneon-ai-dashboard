import AppKit
import DashboardCore

/// Finds the Xeneon Edge among the connected screens (rule: `DisplayRules.isEdge`).
@MainActor
enum DisplayLocator {
    static func edgeScreen(in screens: [NSScreen] = NSScreen.screens) -> NSScreen? {
        screens.first { screen in
            DisplayRules.isEdge(
                name: screen.localizedName,
                pixelWidth: Int((screen.frame.width * screen.backingScaleFactor).rounded()),
                pixelHeight: Int((screen.frame.height * screen.backingScaleFactor).rounded())
            )
        }
    }
}
