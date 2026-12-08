import CoreGraphics
import Testing
@testable import DashboardCore

struct WindowRescueTests {
    private let main = CGRect(x: 0, y: 0, width: 1728, height: 1079)
    private let right = CGRect(x: 1728, y: 0, width: 2560, height: 1415)

    @Test func windowOnAConnectedScreenStays() {
        let frame = CGRect(x: 100, y: 100, width: 1200, height: 800)
        #expect(WindowRescue.relocated(frame, screens: [main, right], target: main) == nil)
    }

    @Test func windowStraddlingTwoScreensStays() {
        let frame = CGRect(x: 1500, y: 100, width: 1200, height: 800)
        #expect(WindowRescue.relocated(frame, screens: [main, right], target: main) == nil)
    }

    @Test func windowLeftOnARemovedScreenMovesToTheTargetCentre() {
        let frame = CGRect(x: 2000, y: 200, width: 1200, height: 800)
        let moved = WindowRescue.relocated(frame, screens: [main], target: main)
        #expect(moved == CGRect(x: 264, y: 139.5, width: 1200, height: 800))
    }

    /// Launch with the remembered frame on a left-side display (negative x) that is no longer connected.
    @Test func windowOnARemovedLeftDisplayMovesToTheTargetCentre() {
        let frame = CGRect(x: -1799, y: 982, width: 1200, height: 932)
        let moved = WindowRescue.relocated(frame, screens: [main], target: main)
        #expect(moved == CGRect(x: 264, y: 73.5, width: 1200, height: 932))
    }

    @Test func windowOnAConnectedLeftDisplayStays() {
        let left = CGRect(x: -2560, y: 0, width: 2560, height: 1415)
        let frame = CGRect(x: -1799, y: 100, width: 1200, height: 932)
        #expect(WindowRescue.relocated(frame, screens: [left, main], target: main) == nil)
    }

    @Test func aSliverOnScreenIsNotReachable() {
        let span = AppConstants.windowMinimumVisibleSpan
        let frame = CGRect(x: main.maxX - span.width + 1, y: 100, width: 1200, height: 800)
        #expect(WindowRescue.relocated(frame, screens: [main], target: main) != nil)
    }

    @Test func tooBigWindowShrinksToTheTarget() {
        let frame = CGRect(x: 5000, y: 0, width: 2400, height: 1300)
        #expect(WindowRescue.relocated(frame, screens: [main], target: main) == main)
    }

    @Test func noScreensChangesNothing() {
        let frame = CGRect(x: 5000, y: 0, width: 1200, height: 800)
        #expect(WindowRescue.relocated(frame, screens: [], target: main) == nil)
    }
}
