import AppKit

/// Full screen of the dashboard window: whether it is full screen or moving in or out (AppKit drops
/// `.fullScreen` from the style mask as soon as the exit starts), and an action to run once it has left.
@MainActor
final class FullScreenTracker {
    /// After each finished transition: `true` when the window is now full screen.
    var onChange: ((Bool) -> Void)?

    private let window: NSWindow
    private var isInTransition = false
    private var actionAfterExit: (() -> Void)?
    private var observers: [NSObjectProtocol] = []

    init(window: NSWindow) {
        self.window = window
        observe()
    }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    var isFullScreen: Bool { window.styleMask.contains(.fullScreen) }

    /// Full screen, or entering or leaving it: the frame and style belong to AppKit until it is done.
    var isBusy: Bool { isFullScreen || isInTransition }

    /// Leaves full screen and runs `action` once out; a later call replaces an earlier action.
    func runAfterExit(_ action: @escaping () -> Void) {
        actionAfterExit = action
        if isFullScreen, !isInTransition { window.toggleFullScreen(nil) }
    }

    /// Forgets a waiting action (a newer placement wins).
    func cancelPendingAction() {
        actionAfterExit = nil
    }

    // MARK: Private

    private func observe() {
        let center = NotificationCenter.default
        let events: [(Notification.Name, @MainActor (FullScreenTracker) -> Void)] = [
            (NSWindow.willEnterFullScreenNotification, { $0.isInTransition = true }),
            (NSWindow.willExitFullScreenNotification, { $0.isInTransition = true }),
            (NSWindow.didEnterFullScreenNotification, { $0.finished(isFullScreen: true) }),
            (NSWindow.didExitFullScreenNotification, { $0.finished(isFullScreen: false) }),
        ]
        observers = events.map { name, handle in
            center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    handle(self)
                }
            }
        }
    }

    private func finished(isFullScreen: Bool) {
        isInTransition = false
        onChange?(isFullScreen)
        if isFullScreen {
            // Asked to leave while still entering.
            if actionAfterExit != nil { window.toggleFullScreen(nil) }
            return
        }
        // Next turn: AppKit restores the pre-full-screen frame after this notification, which would undo a
        // placement made now.
        DispatchQueue.main.async { [weak self] in
            guard let self, !isBusy else { return }
            let action = actionAfterExit
            actionAfterExit = nil
            action?()
        }
    }
}
