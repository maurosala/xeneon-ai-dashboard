import Foundation
import Testing
import DashboardCore
@testable import XeneonAIDashboard

struct RequestNotificationTests {
    @Test func onlyNewRequestsForVisibleProvidersTriggerWhileTheDashboardIsHidden() {
        let launch = Date(timeIntervalSince1970: 100)
        func waiting(_ provider: Provider, _ id: String, _ seconds: TimeInterval) -> SessionSnapshot {
            .init(provider: provider, sessionId: id, project: "Test Project",
                  state: .waiting(.permission, since: launch.addingTimeInterval(seconds)), lastAction: nil)
        }
        let old = waiting(.claude, "old", -1)
        let seenOnScreen = waiting(.claude, "on-screen", 1)
        let hiddenProvider = waiting(.codex, "hidden", 2)
        let first = waiting(.claude, "new", 3)
        let next = waiting(.claude, "new", 4)
        let markedWhileOff = waiting(.claude, "off", 5)
        var policy = RequestNotificationPolicy(launchedAt: launch)

        #expect(policy.arrivals(in: [old, seenOnScreen], visibleProviders: [.claude],
                                isWindowVisible: true, isEnabled: true).isEmpty)
        #expect(policy.arrivals(in: [markedWhileOff], visibleProviders: [.claude],
                                isWindowVisible: false, isEnabled: false).isEmpty)
        #expect(policy.arrivals(in: [old, seenOnScreen, markedWhileOff, hiddenProvider, first],
                                visibleProviders: [.claude], isWindowVisible: false, isEnabled: true) == [first])
        #expect(policy.arrivals(in: [hiddenProvider, first], visibleProviders: [.claude, .codex],
                                isWindowVisible: false, isEnabled: true).isEmpty)
        #expect(policy.arrivals(in: [next], visibleProviders: [.claude],
                                isWindowVisible: false, isEnabled: true) == [next])
    }
}
