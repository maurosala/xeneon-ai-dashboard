import Foundation
import Testing
@testable import DashboardCore

private let rome: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
    return calendar
}()

private func romeTime(day: Int, hour: Int, minute: Int) -> Date {
    rome.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private let now = romeTime(day: 10, hour: 15, minute: 0)

private func event(
    _ kind: ActivityKind, at: Date = now, provider: Provider = .claude, key: String = "claude:s1"
) -> ActivityEvent {
    ActivityEvent(at: at, provider: provider, sessionKey: key, project: "xeneon", kind: kind, source: .hooks)
}

private func ticker(_ events: [ActivityEvent], state: DashboardState = .empty) -> String {
    ActivityLine.ticker(events: events, state: state, now: now, calendar: rome)
}

private func counts(working: Int, needsYou: Int, ready: Int) -> DashboardState {
    DashboardState(limits: [:], sessions: [], waitingCount: needsYou, workingCount: working, readyCount: ready,
                   daily: [], todayTotal: 0, topProjectsToday: [])
}

@Suite struct ActivityLineTests {
    @Test func tickerListsNewestPrimaryEvents() {
        let events = [
            event(.needsApproval(.permission, tool: nil), at: romeTime(day: 10, hour: 14, minute: 5)),
            event(.answerReady, at: romeTime(day: 10, hour: 13, minute: 40), provider: .codex, key: "codex:s2"),
        ]
        #expect(ticker(events) == "14:05 // CLAUDE NEEDS YOU // 13:40 // CODEX ANSWER READY")
    }

    @Test func tickerSkipsSecondaryEvents() {
        let events = [
            event(.toolChanged("Read"), at: romeTime(day: 10, hour: 14, minute: 6)),
            event(.startedWorking, at: romeTime(day: 10, hour: 14, minute: 5)),
        ]
        #expect(ticker(events) == "14:05 // CLAUDE WORKING")
    }

    @Test func tickerCapsAtTen() {
        let events = (0..<(AppConstants.tickerEventCount + 5)).map {
            event(.idle, at: now.addingTimeInterval(-TimeInterval($0) * 60), key: "claude:s\($0)")
        }
        let items = ticker(events).components(separatedBy: " // ")
        // Each item is a time and a phrase: two segments.
        #expect(items.count == AppConstants.tickerEventCount * 2)
        #expect(AppConstants.tickerEventCount == 10)
    }

    @Test func tickerFallsBackToCounts() {
        #expect(ticker([], state: counts(working: 2, needsYou: 1, ready: 3)) == "2 WORKING // 1 NEEDS YOU // 3 READY")
        let secondaryOnly = [event(.toolChanged("Bash"))]
        #expect(ticker(secondaryOnly, state: counts(working: 0, needsYou: 0, ready: 0)) == "0 WORKING // 0 NEEDS YOU // 0 READY")
    }

    @Test func tickerYesterdayStamp() {
        let events = [event(.ended, at: romeTime(day: 9, hour: 23, minute: 40), provider: .antigravity, key: "antigravity:s")]
        #expect(ticker(events) == "YESTERDAY 23:40 // ANTIGRAVITY ENDED")
    }

    @Test func tickerKindWords() {
        let kinds: [(ActivityKind, String)] = [
            (.needsApproval(.plan, tool: nil), "NEEDS YOU"), (.needsAnswer(.question), "NEEDS YOU"), (.answerReady, "ANSWER READY"),
            (.startedWorking, "WORKING"), (.failed(.rateLimit), "ERROR"), (.failed(nil), "ERROR"),
            (.idle, "IDLE"), (.ended, "ENDED"),
        ]
        for (kind, word) in kinds {
            #expect(ticker([event(kind)]) == "15:00 // CLAUDE \(word)")
        }
    }

    @Test func rowTextForEachKind() {
        let cases: [(ActivityKind, String)] = [
            (.needsApproval(.permission, tool: nil), "Needs approval"), (.needsApproval(.sandbox, tool: nil), "Needs approval"),
            (.needsApproval(.permission, tool: "Bash"), "Needs approval · Bash"),
            (.needsApproval(.plan, tool: nil), "Proposes a plan"), (.needsApproval(.plan, tool: "ExitPlanMode"), "Proposes a plan"), (.needsAnswer(.question), "Needs answer"),
            (.needsAnswer(.dialog), "Needs answer"), (.answerReady, "Answer ready"), (.startedWorking, "Working"),
            (.toolChanged("Read"), "Using Read"), (.failed(.rateLimit), "Error · Usage limit reached"),
            (.failed(nil), "Error"), (.idle, "Idle"), (.ended, "Ended"),
        ]
        for (kind, text) in cases {
            let row = ActivityLine.row(event(kind, at: romeTime(day: 10, hour: 14, minute: 5)), now: now, calendar: rome)
            #expect(row.text == text)
            #expect(row.time == "14:05")
            #expect(row.provider == "CLAUDE")
        }
    }

    @Test func rowTimeOfAnEarlierDayCarriesTheDay() {
        let row = ActivityLine.row(event(.idle, at: romeTime(day: 9, hour: 23, minute: 40)), now: now, calendar: rome)
        #expect(row.time == "YESTERDAY 23:40")
    }

    /// A row is titled like the list: the session's title while it exists, else the event's project, else the
    /// list's fallback from the id in the session key ("Conversation 8b9c0d" for a gone untitled Antigravity one).
    @Test func rowTitleFollowsTheListRule() {
        let named = SessionSnapshot(
            provider: .claude, sessionId: "s1", project: "xeneon", state: .working(since: now), lastAction: nil,
            name: "homepage SEO check"
        )
        #expect(event(.startedWorking).title(session: named) == "homepage SEO check")
        #expect(event(.startedWorking).title(session: nil) == "xeneon")
        let gone = ActivityEvent(
            at: now, provider: .antigravity, sessionKey: "antigravity:9f3c2a71-0b4e-4d2a-8c1f-5e6d7a8b9c0d",
            project: " ", kind: .ended, source: .hooks
        )
        #expect(gone.title(session: nil) == "Conversation 8b9c0d")
    }
}
