import Foundation
import Testing
@testable import DashboardCore

/// The window a quota card (and each of its group rows) shows: the selected one when it has a reading, otherwise the
/// one that has (Review Focus 3: a weekly-only account on a card set to 5H shows the weekly ring, not an empty one).
struct QuotaWindowChoiceTests {
    private let reset = Date(timeIntervalSince1970: 2_000_000)
    private let none = LimitDisplay.unavailable(recentEffectiveTokens: 0)

    private func display(fiveHour: LimitDisplay, weekly: LimitDisplay) -> ProviderLimitDisplay {
        ProviderLimitDisplay(fiveHour: fiveHour, weekly: weekly, source: .antigravityCLI, observedAt: reset)
    }

    @Test func cardFallsBackToTheWindowTheReadingHas() {
        let weeklyOnly = display(fiveHour: none, weekly: .official(100, resetsAt: reset))
        #expect(QuotaWindowChoice.shown(selected: .fiveHour, display: weeklyOnly) == .weekly)
        let fiveHourOnly = display(fiveHour: .estimated(40, resetsAt: reset), weekly: none)
        #expect(QuotaWindowChoice.shown(selected: .weekly, display: fiveHourOnly) == .fiveHour)
    }

    /// A window the plan does not have is no reading: a card set to 5H shows the weekly ring.
    @Test func notOfferedWindowFallsBackToTheOther() {
        let weeklyPlan = display(fiveHour: .notOffered, weekly: .official(0, resetsAt: reset))
        #expect(QuotaWindowChoice.shown(selected: .fiveHour, display: weeklyPlan) == .weekly)
    }

    /// Official, estimated and reset-since-observed are all readings: the selected window keeps the ring.
    @Test func selectedWindowWinsWhenItHasAReading() {
        for selectedWindow in [LimitDisplay.official(10, resetsAt: reset), .estimated(10, resetsAt: reset),
                               .resetSinceObserved(resetsAt: reset)] {
            let both = display(fiveHour: selectedWindow, weekly: .official(50, resetsAt: reset))
            #expect(QuotaWindowChoice.shown(selected: .fiveHour, display: both) == .fiveHour, "\(selectedWindow)")
        }
        let both = display(fiveHour: .official(10, resetsAt: reset), weekly: .official(50, resetsAt: reset))
        #expect(QuotaWindowChoice.shown(selected: .weekly, display: both) == .weekly)
    }

    @Test func noReadingKeepsSelected() {
        let empty = ProviderLimitDisplay(fiveHour: none, weekly: none)
        #expect(QuotaWindowChoice.shown(selected: .fiveHour, display: empty) == .fiveHour)
        #expect(QuotaWindowChoice.shown(selected: .weekly, display: empty) == .weekly)
    }

    /// A group row follows the same rule as the card, on its own windows.
    @Test func groupRowFallsBackLikeTheCard() {
        let weeklyOnly = QuotaGroupDisplay(name: "Claude and GPT Models", fiveHour: none, weekly: .official(0, resetsAt: reset))
        #expect(QuotaWindowChoice.shown(selected: .fiveHour, group: weeklyOnly) == .weekly)
        let both = QuotaGroupDisplay(name: "Gemini Models", fiveHour: .official(20, resetsAt: reset), weekly: .official(50, resetsAt: reset))
        #expect(QuotaWindowChoice.shown(selected: .fiveHour, group: both) == .fiveHour)
        let empty = QuotaGroupDisplay(name: "Empty", fiveHour: none, weekly: none)
        #expect(QuotaWindowChoice.shown(selected: .weekly, group: empty) == .weekly)
    }
}
