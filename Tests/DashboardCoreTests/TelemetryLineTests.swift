import Foundation
import Testing
@testable import DashboardCore

private let reset = Date(timeIntervalSince1970: 2_000_000_000)

private func state(claude: LimitDisplay, codex: LimitDisplay) -> DashboardState {
    DashboardState(
        limits: [.claude: ProviderLimitDisplay(fiveHour: claude, weekly: .unavailable(recentEffectiveTokens: 0)),
                 .codex: ProviderLimitDisplay(fiveHour: codex, weekly: .unavailable(recentEffectiveTokens: 0))],
        sessions: [], waitingCount: 2, workingCount: 3, daily: [], todayTotal: 4_100_000, topProjectsToday: [])
}

private func localTime(hour: Int, minute: Int) -> Date {
    Calendar.autoupdatingCurrent.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: hour, minute: minute))!
}

/// Ruling R8: the limit segments print the remaining share, like the quota cards.
@Test func telemetryFullLine() {
    let at = localTime(hour: 15, minute: 47)
    let line = TelemetryLine.text(state: state(claude: .official(62, resetsAt: reset), codex: .official(12, resetsAt: reset)),
                                  anthropicUpdatedAt: at, now: at)
    #expect(line == "CLAUDE 5H LEFT 38% // CODEX 5H LEFT 88% // 2 WAITING // 3 WORKING // TOKENS TODAY 4.1M // ANTHROPIC 15:47")
}

@Test func telemetryUnavailableLimit() {
    let line = TelemetryLine.text(state: state(claude: .official(62, resetsAt: reset), codex: .unavailable(recentEffectiveTokens: 5)),
                                  anthropicUpdatedAt: nil, now: .now)
    #expect(line.contains("CODEX 5H N/A // "))
}

@Test func telemetryEstimatedLimits() {
    let line = TelemetryLine.text(state: state(claude: .estimated(42, resetsAt: reset), codex: .resetSinceObserved(resetsAt: reset)),
                                  anthropicUpdatedAt: nil, now: .now)
    #expect(line.hasPrefix("CLAUDE 5H LEFT ~58% // CODEX 5H UPDATE DUE // "))
}

@Test func telemetryWithoutAnthropicTime() {
    let line = TelemetryLine.text(state: state(claude: .official(62, resetsAt: reset), codex: .official(12, resetsAt: reset)),
                                  anthropicUpdatedAt: nil, now: .now)
    #expect(line == "CLAUDE 5H LEFT 38% // CODEX 5H LEFT 88% // 2 WAITING // 3 WORKING // TOKENS TODAY 4.1M")
}

@Test func telemetryMissingProviderIsUnavailable() {
    let line = TelemetryLine.text(state: .empty, anthropicUpdatedAt: nil, now: .now)
    #expect(line.hasPrefix("CLAUDE 5H N/A // CODEX 5H N/A // 0 WAITING // 0 WORKING // TOKENS TODAY 0"))
}

private let rome: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
    return calendar
}()

private func romeTime(day: Int, month: Int = 12, hour: Int, minute: Int) -> Date {
    rome.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
}

private func anthropicSegment(updated: Date, now: Date) -> String {
    let line = TelemetryLine.text(state: .empty, anthropicUpdatedAt: updated, now: now, calendar: rome)
    return line.components(separatedBy: TelemetryCopy.separator).last ?? ""
}

/// A stale Anthropic read never passes for today's: it carries its day, like the menu.
@Test func telemetryAnthropicTimeCarriesItsDay() {
    let now = romeTime(day: 8, hour: 0, minute: 10)
    #expect(anthropicSegment(updated: romeTime(day: 8, hour: 0, minute: 5), now: now) == "ANTHROPIC 00:05")
    #expect(anthropicSegment(updated: romeTime(day: 7, hour: 23, minute: 59), now: now) == "ANTHROPIC YESTERDAY 23:59")
    #expect(anthropicSegment(updated: romeTime(day: 30, month: 11, hour: 14, minute: 7), now: now) == "ANTHROPIC 30/11 14:07")
}

/// Ruling R8: the ticker shows the remaining share, labelled, like the cards ("RESIDUO 38%", "RESIDUO ~91%").
@Test func limitValueFormatterUsesTheCallersWords() {
    let words = (label: "LEFT", prefix: "≈", awaiting: "wait", unavailable: "none")
    func text(_ display: LimitDisplay?) -> String {
        LimitValueFormatter.text(display, remainingLabel: words.label, estimatedPrefix: words.prefix,
                                 awaitingUpdate: words.awaiting, unavailable: words.unavailable)
    }
    #expect(text(.official(62, resetsAt: reset)) == "LEFT 38%")
    #expect(text(.estimated(41.6, resetsAt: reset)) == "LEFT ≈58%")
    #expect(text(.resetSinceObserved(resetsAt: reset)) == "wait")
    #expect(text(.unavailable(recentEffectiveTokens: 9)) == "none")
    #expect(text(nil) == "none")
}

/// A passed reset reads "UPDATE DUE", so it is never confused with the waiting count ("2 WAITING").
@Test func tickerShowsUpdateDueForPassedReset() {
    let line = TelemetryLine.text(state: state(claude: .resetSinceObserved(resetsAt: reset), codex: .official(12, resetsAt: reset)),
                                  anthropicUpdatedAt: nil, now: .now)
    #expect(line.hasPrefix("CLAUDE 5H UPDATE DUE // CODEX 5H LEFT 88% // "))
    // The waiting count reads "WAITING": a passed reset must not look like it.
    #expect(!TelemetryCopy.awaitingUpdate.contains(TelemetryCopy.waiting))
    #expect(!line.contains("~0%"))
}

@Test func telemetryOmitsHiddenProviders() {
    let visible: Set<Provider> = [.codex]
    let projected = VisibleProjection.project(
        state(claude: .official(62, resetsAt: reset), codex: .official(12, resetsAt: reset)), visible: visible)
    let line = TelemetryLine.text(state: projected, visible: visible, anthropicUpdatedAt: nil, now: .now)
    #expect(!line.contains("CLAUDE"))
    #expect(line.contains("CODEX"))
}

@Test func telemetryOmitsTheAnthropicReadWhenClaudeIsHidden() {
    let read = romeTime(day: 8, hour: 15, minute: 47)
    let hidden = TelemetryLine.text(state: .empty, visible: [.codex], anthropicUpdatedAt: read, now: read, calendar: rome)
    let shown = TelemetryLine.text(state: .empty, visible: [.claude], anthropicUpdatedAt: read, now: read, calendar: rome)

    #expect(!hidden.contains(TelemetryCopy.anthropic))
    #expect(shown.hasSuffix("\(TelemetryCopy.anthropic) 15:47"))
}
