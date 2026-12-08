import AppKit
import SwiftUI
import DashboardCore

/// The one dashboard window, restyled for the current mode (spec §6).
/// `.edge`: borderless over the whole Edge screen, on every Space. `.window`: a normal resizable window whose
/// frame is remembered under `ShellSettings.windowAutosaveName`; it can go full screen. Closing it only hides it.
/// `animationGate` follows this window's visibility, so the HUD clock stops while it cannot be seen.
/// The appearance (solid or translucent, blur) is kept across mode switches and full screen.
@MainActor
final class EdgeWindowController {
    /// Called when the window enters (`true`) or leaves (`false`) full screen.
    var onFullScreenChange: ((Bool) -> Void)?

    private let window: NSWindow
    private let contentView: TranslucentContentView
    private let fullScreen: FullScreenTracker
    private var appearance = AppearanceSettings.standard

    init(rootView: some View, animationGate: AnimationGate) {
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: ShellSettings.windowDefaultSize),
            styleMask: ShellSettings.windowStyle, backing: .buffered, defer: false
        )
        contentView = TranslucentContentView(content: NSHostingView(rootView: rootView))
        window.isReleasedWhenClosed = false
        window.title = Copy.appName
        window.appearance = NSAppearance(named: ShellSettings.windowAppearance)
        window.contentView = contentView
        fullScreen = FullScreenTracker(window: window)
        applyAppearance(appearance)
        animationGate.track(window)
        fullScreen.onChange = { [weak self] isFullScreen in
            guard let self else { return }
            applyAppearance(appearance)
            onFullScreenChange?(isFullScreen)
        }
    }

    /// Restyles the window for `mode` and shows it, activating the app only when `activates`.
    /// `.edge` needs the Edge screen; without it nothing changes. From full screen, `.edge` first leaves full
    /// screen and is placed once that has finished.
    func apply(_ mode: WindowMode, edgeScreen: NSScreen?, activates: Bool) {
        fullScreen.cancelPendingAction()
        switch mode {
        case .edge:
            guard let edgeScreen else { return }
            if fullScreen.isBusy {
                fullScreen.runAfterExit { [weak self] in
                    self?.apply(.edge, edgeScreen: edgeScreen, activates: activates)
                }
                return
            }
            placeOnEdge(edgeScreen)
        case .window, .floating: // Task 5: floating level and no-focus behaviour
            // Already a window while full screen: restyling would fight AppKit's full-screen style and frame.
            if !fullScreen.isBusy { placeAsWindow() }
        }
        applyAppearance(appearance)
        if activates { show() } else { window.orderFrontRegardless() }
    }

    /// Activates the app and brings the window to the front.
    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    /// Enters or leaves full screen (window mode only: the Edge strip has no full-screen behavior).
    func toggleFullScreen() {
        guard window.collectionBehavior.contains(.fullScreenPrimary) else { return }
        fullScreen.cancelPendingAction()
        show()
        window.toggleFullScreen(nil)
    }

    /// Solid: an opaque window in the HUD background color, with the standard (dark) titlebar. Translucent: a clear
    /// window with a transparent titlebar, with the desktop blurred behind the dashboard when blur is on; the
    /// dashboard draws its base fill at the chosen opacity. Only the titlebar's look changes here, never the style
    /// mask: `.fullSizeContentView` stays, so the safe area does not move and full screen is left alone.
    func applyAppearance(_ settings: AppearanceSettings) {
        appearance = settings
        window.titlebarAppearsTransparent = settings.isTranslucent
        window.isOpaque = !settings.isTranslucent
        window.backgroundColor = settings.isTranslucent ? .clear : NSColor(Theme.Palette.background)
        contentView.setBlur(settings.showsBlur)
        // A transparent window's shadow follows its content: recompute it for the new look.
        window.invalidateShadow()
    }

    // MARK: Private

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
        window.styleMask = ShellSettings.windowStyle.union(ShellSettings.windowContentStyle)
        window.collectionBehavior = ShellSettings.windowCollectionBehavior
        window.level = ShellSettings.windowLevel
        window.hasShadow = true
        window.contentMinSize = Self.withTitlebar(ShellSettings.windowMinContentSize)
        // Empty name: first placement or coming back from the Edge → restore the remembered frame.
        if window.frameAutosaveName.isEmpty, !window.setFrameUsingName(ShellSettings.windowAutosaveName) {
            window.setContentSize(Self.withTitlebar(ShellSettings.windowDefaultSize))
            window.center()
        }
        window.setFrameAutosaveName(ShellSettings.windowAutosaveName)
    }

    /// The content now includes the titlebar: a size for the dashboard below it, plus the titlebar height.
    private static func withTitlebar(_ size: CGSize) -> CGSize {
        NSWindow.frameRect(forContentRect: CGRect(origin: .zero, size: size), styleMask: ShellSettings.windowStyle).size
    }
}
