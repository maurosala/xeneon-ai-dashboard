import AppKit
import DashboardCore

/// Decides whether the continuous animations run (`AnimationPolicy`): only while the dashboard window is visible, the
/// screens are awake, "Riduci movimento" is off and the animation style is live. Its observers are the app's only
/// ones for these inputs, so it also shares them:
///
/// - Window visibility: the occlusion state of the window passed to `track(_:)` (covers hidden, minimized and fully
///   covered, in every window mode). A new window replaces the old one.
/// - Screens: `NSWorkspace` `screensDidSleep` / `screensDidWake`.
/// - Both are published as `presence` and reported to `onPresenceChange` (the `claude agents` poller).
/// - Accessibility: reduce motion, reduce transparency and increase contrast, re-read on
///   `accessibilityDisplayOptionsDidChange`; observable as `accessibility` and reported to `onAccessibilityChange`.
@MainActor
@Observable
final class AnimationGate {
    var style: AnimationStyle = .live {
        didSet { update() }
    }
    private(set) var isAnimating = false
    /// When the animations last started. Phases count from here, so resumed animations start at rest, like the still
    /// frame.
    private(set) var startedAt = Date()
    /// Views read it (through `DashboardScreen`'s environment values).
    private(set) var accessibility = AccessibilityOptions.current {
        didSet {
            guard accessibility != oldValue else { return }
            update()
            onAccessibilityChange?(accessibility)
        }
    }

    /// Not observed by views: only `isAnimating` and the poller depend on it.
    @ObservationIgnored private(set) var presence = DisplayPresence(isWindowVisible: false, areDisplaysAwake: true) {
        didSet {
            guard presence != oldValue else { return }
            update()
            onPresenceChange?(presence)
        }
    }
    @ObservationIgnored var onPresenceChange: ((DisplayPresence) -> Void)?
    @ObservationIgnored var onAccessibilityChange: ((AccessibilityOptions) -> Void)?
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var windowObserver: NSObjectProtocol?

    /// Starts watching the screens and the accessibility display options.
    func start() {
        guard workspaceObservers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [
            observe(center, NSWorkspace.screensDidSleepNotification) { $0.presence.areDisplaysAwake = false },
            observe(center, NSWorkspace.screensDidWakeNotification) { $0.presence.areDisplaysAwake = true },
            observe(center, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) {
                $0.accessibility = .current
            },
        ]
        accessibility = .current
    }

    func stop() {
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers = []
        if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) }
        windowObserver = nil
    }

    /// Follows the occlusion state of `window`, the dashboard window, from now on.
    func track(_ window: NSWindow) {
        if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) }
        windowObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
        ) { [weak self, weak window] _ in
            MainActor.assumeIsolated {
                guard let window else { return }
                self?.presence.isWindowVisible = window.occlusionState.contains(.visible)
            }
        }
        presence.isWindowVisible = window.occlusionState.contains(.visible)
    }

    // MARK: Private

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, _ apply: @escaping @MainActor (AnimationGate) -> Void
    ) -> NSObjectProtocol {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                apply(self)
            }
        }
    }

    private func update() {
        let next = AnimationPolicy.isAnimating(
            windowVisible: presence.isWindowVisible, displaysAwake: presence.areDisplaysAwake,
            reduceMotion: accessibility.reduceMotion, style: style
        )
        guard next != isAnimating else { return }
        if next { startedAt = Date() }
        isAnimating = next
    }
}
