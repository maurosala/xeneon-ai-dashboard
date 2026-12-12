import Foundation
import DashboardCore
import UserNotifications

/// A request is only a notification candidate the first time we see it, regardless of visibility and permission.
struct RequestNotificationPolicy {
    let launchedAt: Date
    private var observed = RequestHighlights()

    mutating func arrivals(
        in sessions: [SessionSnapshot], visibleProviders: Set<Provider>, isWindowVisible: Bool, isEnabled: Bool
    ) -> [SessionSnapshot] {
        sessions.filter { session in
            guard session.state.statusKind.isRequest, !session.hasEndedProcess,
                  session.state.since > launchedAt, observed.claim(RequestKey(session)) else { return false }
            return isEnabled && !isWindowVisible && visibleProviders.contains(session.provider)
        }
    }
}

@MainActor
@Observable
final class RequestNotifications: NSObject, UNUserNotificationCenterDelegate {
    private(set) var isEnabled: Bool
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @ObservationIgnored var onOpen: (() -> Void)?
    @ObservationIgnored private var policy = RequestNotificationPolicy(launchedAt: Date())
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var authorizationTask: Task<Void, Never>?
    // A standalone SwiftPM executable has no app identity with which to register for notifications.
    let isAvailable = Bundle.main.bundleIdentifier != nil
    @ObservationIgnored private lazy var center: UNUserNotificationCenter? = isAvailable ? .current() : nil

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: ShellSettings.requestNotificationsKey)
    }

    func start() {
        policy = RequestNotificationPolicy(launchedAt: Date())
        center?.delegate = self
        refreshAuthorization()
    }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        defaults.set(enabled, forKey: ShellSettings.requestNotificationsKey)
        if enabled { refreshAuthorization(requestIfNeeded: true) }
    }

    func refreshAuthorization(requestIfNeeded: Bool = false) {
        authorizationTask?.cancel()
        authorizationTask = Task { [weak self] in
            guard let self, let center else { return }
            var status = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled else { return }
            if requestIfNeeded, isEnabled, status == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert])
                status = await center.notificationSettings().authorizationStatus
            }
            guard !Task.isCancelled else { return }
            authorization = status
        }
    }

    func observe(_ sessions: [SessionSnapshot], visibleProviders: Set<Provider>, isWindowVisible: Bool) {
        guard let center else { return }
        for session in policy.arrivals(in: sessions, visibleProviders: visibleProviders, isWindowVisible: isWindowVisible,
                                       isEnabled: isEnabled) {
            let content = UNMutableNotificationContent()
            content.title = Copy.requestNotificationTitle(session.provider)
            if !session.project.isEmpty { content.body = session.project }
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        await openDashboard()
    }

    private func openDashboard() { onOpen?() }
}
