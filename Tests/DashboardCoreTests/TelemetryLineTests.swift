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

@Test func telemetryFullLine() {
    let at = localTime(hour: 15, minute: 47)
    let line = TelemetryLine.text(state: state(claude: .official(62, resetsAt: reset), codex: .official(12, resetsAt: reset)),
                                  anthropicUpdatedAt: at, now: at)
    #expect(line == "CLAUDE 5H 62% // CODEX 5H 12% // 2 IN ATTESA // 3 AL LAVORO // TOKEN OGGI 4,1M // ANTHROPIC 15:47")
}

@Test func telemetryUnavailableLimit() {
    let line = TelemetryLine.text(state: state(claude: .official(62, resetsAt: reset), codex: .unavailable(recentEffectiveTokens: 5)),
                                  anthropicUpdatedAt: nil, now: .now)
    #expect(line.contains("CODEX 5H N/D // "))
}

@Test func telemetryEstimatedLimits() {
    let line = TelemetryLine.text(state: state(claude: .estimated(42, resetsAt: reset), codex: .resetSinceObserved(resetsAt: reset)),
                                  anthropicUpdatedAt: nil, now: .now)
    #expect(line.hasPrefix("CLAUDE 5H ~42% // CODEX 5H ~0% // "))
}

@Test func telemetryWithoutAnthropicTime() {
    let line = TelemetryLine.text(state: state(claude: .official(62, resetsAt: reset), codex: .official(12, resetsAt: reset)),
                                  anthropicUpdatedAt: nil, now: .now)
    #expect(line == "CLAUDE 5H 62% // CODEX 5H 12% // 2 IN ATTESA // 3 AL LAVORO // TOKEN OGGI 4,1M")
}

@Test func telemetryMissingProviderIsUnavailable() {
    let line = TelemetryLine.text(state: .empty, anthropicUpdatedAt: nil, now: .now)
    #expect(line.hasPrefix("CLAUDE 5H N/D // CODEX 5H N/D // 0 IN ATTESA // 0 AL LAVORO // TOKEN OGGI 0"))
}
