import AppKit
import DashboardCore

/// Decides whether the HUD clock runs (`AnimationPolicy`): only while the dashboard window is visible, the screens
/// are awake, "Riduci movimento" is off and the animation style is live.
///
/// - Window visibility: the occlusion state of the window passed to `track(_:)` (covers hidden, minimized and fully
///   covered, in both window modes). A new window replaces the old one.
/// - Screens: `NSWorkspace` `screensDidSleep` / `screensDidWake`.
/// - Reduce motion: `accessibilityDisplayShouldReduceMotion`, re-read on `accessibilityDisplayOptionsDidChange`.
@MainActor
@Observable
final class AnimationGate {
    /// From the appearance settings (Task 4); live until then.
    var style: AnimationStyle = .live {
        didSet { update() }
    }
    private(set) var isAnimating = false
    /// When the clock last started. Phases count from here, so a resumed clock starts at rest, like the still frame.
    private(set) var startedAt = Date()

    @ObservationIgnored private var isWindowVisible = false {
        didSet { update() }
    }
    @ObservationIgnored private var areDisplaysAwake = true {
        didSet { update() }
    }
    @ObservationIgnored private var isReduceMotionOn = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        didSet { update() }
    }
    @ObservationIgnored private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var windowObserver: NSObjectProtocol?

    /// Starts watching the screens and the reduce-motion setting.
    func start() {
        guard workspaceObservers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [
            observe(center, NSWorkspace.screensDidSleepNotification) { $0.areDisplaysAwake = false },
            observe(center, NSWorkspace.screensDidWakeNotification) { $0.areDisplaysAwake = true },
            observe(center, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) {
                $0.isReduceMotionOn = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            },
        ]
        isReduceMotionOn = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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
                self?.isWindowVisible = window.occlusionState.contains(.visible)
            }
        }
        isWindowVisible = window.occlusionState.contains(.visible)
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
            windowVisible: isWindowVisible, displaysAwake: areDisplaysAwake, reduceMotion: isReduceMotionOn, style: style
        )
        guard next != isAnimating else { return }
        if next { startedAt = Date() }
        isAnimating = next
    }
}
