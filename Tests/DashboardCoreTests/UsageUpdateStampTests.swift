import Foundation
import Testing
@testable import DashboardCore

/// M6 and I1: when the Anthropic limits were last updated, as the menu shows it.
struct UsageUpdateStampTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func todayGivesTimeOnly() {
        let stamp = UsageUpdateStampFormatter.stamp(for: date(2026, 12, 8, 9, 5), now: date(2026, 12, 8, 18, 0),
                                                    calendar: calendar)
        #expect(stamp == UsageUpdateStamp(day: .today, time: "09:05"))
    }

    @Test func yesterdayAcrossMidnight() {
        let stamp = UsageUpdateStampFormatter.stamp(for: date(2026, 12, 7, 23, 59), now: date(2026, 12, 8, 0, 10),
                                                    calendar: calendar)
        #expect(stamp == UsageUpdateStamp(day: .yesterday, time: "23:59"))
    }

    @Test func olderDateGivesDayAndMonth() {
        let stamp = UsageUpdateStampFormatter.stamp(for: date(2026, 11, 30, 14, 7), now: date(2026, 12, 8, 18, 0),
                                                    calendar: calendar)
        #expect(stamp == UsageUpdateStamp(day: .date("30/11"), time: "14:07"))
    }

    @Test func timeIsTwentyFourHourInTheCalendarTimeZone() {
        let afternoon = date(2026, 12, 8, 15, 30)
        #expect(UsageUpdateStampFormatter.stamp(for: afternoon, now: afternoon, calendar: calendar).time == "15:30")
        var utc = calendar
        utc.timeZone = TimeZone(identifier: "UTC")!
        #expect(UsageUpdateStampFormatter.stamp(for: afternoon, now: afternoon, calendar: utc).time == "14:30")
    }

    @Test func lastUpdateIsShownOnlyWhenTheStatusIsNotAnUpdate() {
        let success = date(2026, 12, 8, 9, 5)
        #expect(UsagePollStatus.updated(at: success).lastUpdateToShow(lastSuccess: success) == nil)
        #expect(UsagePollStatus.tokenExpired.lastUpdateToShow(lastSuccess: success) == success)
        #expect(UsagePollStatus.offline.lastUpdateToShow(lastSuccess: nil) == nil)
        // An update made with a token that is not saved: the status is a warning, so the update time is shown under it.
        #expect(UsagePollStatus.tokenUnsaved(updatedAt: success).lastUpdateToShow(lastSuccess: nil) == success)
        #expect(UsagePollStatus.tokenUnsaved(updatedAt: success).successDate == success)
        #expect(UsagePollStatus.updated(at: success).successDate == success)
        #expect(UsagePollStatus.offline.successDate == nil)
    }

    @Test func latestUpdateForTelemetryIsTheNewestStoredAnswerUnlessDisabled() {
        let earlier = date(2026, 12, 8, 9, 5)
        let now = date(2026, 12, 8, 15, 47)
        #expect(UsagePollStatus.updated(at: now).latestUpdate(lastSuccess: now) == now)
        #expect(UsagePollStatus.offline.latestUpdate(lastSuccess: earlier) == earlier)
        #expect(UsagePollStatus.tokenUnsaved(updatedAt: now).latestUpdate(lastSuccess: earlier) == now)
        #expect(UsagePollStatus.waiting.latestUpdate(lastSuccess: nil) == nil)
        #expect(UsagePollStatus.disabled.latestUpdate(lastSuccess: earlier) == nil)
    }
}
