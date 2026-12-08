import AppKit
import SwiftUI
import DashboardCore

/// The one dashboard window, restyled for the current mode (spec §6).
/// `.edge`: borderless over the whole Edge screen, on every Space. `.window`: a normal resizable window whose
/// frame is remembered under `ShellSettings.windowAutosaveName`. Closing it only hides it.
/// `animationGate` follows this window's visibility, so the HUD clock stops while it cannot be seen.
@MainActor
final class EdgeWindowController {
    private let window: NSWindow

    init(rootView: some View, animationGate: AnimationGate) {
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: ShellSettings.windowDefaultSize),
            styleMask: ShellSettings.windowStyle, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.title = Copy.appName
        window.backgroundColor = .black
        window.contentView = NSHostingView(rootView: rootView)
        animationGate.track(window)
    }

    /// Restyles the window for `mode` and shows it, activating the app only when `activates`.
    /// `.edge` needs the Edge screen; without it nothing changes.
    func apply(_ mode: WindowMode, edgeScreen: NSScreen?, activates: Bool) {
        switch mode {
        case .edge:
            guard let edgeScreen else { return }
            placeOnEdge(edgeScreen)
        case .window:
            placeAsWindow()
        }
        if activates { show() } else { window.orderFrontRegardless() }
    }

    /// Activates the app and brings the window to the front.
    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func placeOnEdge(_ screen: NSScreen) {
        // Stop autosaving first, so the Edge frame never overwrites the remembered window frame.
        window.setFrameAutosaveName("")
        window.styleMask = ShellSettings.edgeStyle
        window.collectionBehavior = ShellSettings.edgeCollectionBehavior
        // Covers the Edge's own menu bar strip (separate Spaces). Not verifiable without the device: check on the Edge.
        window.level = ShellSettings.edgeWindowLevel
        window.hasShadow = false
        window.contentMinSize = .zero
        window.setFrame(screen.frame, display: true)
    }

    private func placeAsWindow() {
        window.styleMask = ShellSettings.windowStyle
        window.collectionBehavior = []
        window.level = ShellSettings.windowLevel
        window.hasShadow = true
        window.contentMinSize = ShellSettings.windowMinContentSize
        // Empty name: first placement or coming back from the Edge → restore the remembered frame.
        if window.frameAutosaveName.isEmpty, !window.setFrameUsingName(ShellSettings.windowAutosaveName) {
            window.setContentSize(ShellSettings.windowDefaultSize)
            window.center()
        }
        window.setFrameAutosaveName(ShellSettings.windowAutosaveName)
    }
}
