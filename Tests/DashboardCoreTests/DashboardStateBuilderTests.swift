import Foundation
import Testing
@testable import DashboardCore

private let rome: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
    return calendar
}()

private let now = rome.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 15))!

private func window(_ percent: Double, minutes: Int, resetsAt: Date) -> LimitWindow {
    LimitWindow(usedPercent: percent, windowMinutes: minutes, resetsAt: resetsAt)
}

private func record(_ id: String, at timestamp: Date, output: Int, project: String = "p") -> UsageRecord {
    UsageRecord(
        id: id, provider: .claude, sessionId: "s", project: project, timestamp: timestamp,
        tokens: TokenUsage(input: 0, cacheCreation: 0, cacheRead: 0, output: output, reasoning: 0)
    )
}

private func session(_ id: String, _ state: SessionState) -> SessionSnapshot {
    SessionSnapshot(provider: .claude, sessionId: id, project: "p", state: state, lastAction: nil)
}

@Test func officialLimitShownWhenFresh() {
    let reset = now.addingTimeInterval(3600)
    let display = DashboardStateBuilder.display(
        for: window(42, minutes: 300, resetsAt: reset), observedAt: now, recentEffectiveTokens: 5, now: now
    )
    #expect(display == .official(42, resetsAt: reset))
}

@Test func pastResetShowsResetSinceObserved() {
    let reset = now.addingTimeInterval(-60)
    let display = DashboardStateBuilder.display(
        for: window(90, minutes: 300, resetsAt: reset), observedAt: now, recentEffectiveTokens: 5, now: now
    )
    #expect(display == .resetSinceObserved(resetsAt: reset))
}

@Test func officialLimitObservedLongAgoIsAnEstimate() {
    let reset = now.addingTimeInterval(3600)
    let limit = window(42, minutes: 300, resetsAt: reset)
    let atThreshold = now.addingTimeInterval(-AppConstants.staleLimitsAge)
    let older = atThreshold.addingTimeInterval(-1)
    #expect(DashboardStateBuilder.display(for: limit, observedAt: atThreshold, recentEffectiveTokens: 0, now: now)
        == .official(42, resetsAt: reset))
    #expect(DashboardStateBuilder.display(for: limit, observedAt: older, recentEffectiveTokens: 0, now: now)
        == .estimated(42, resetsAt: reset))
    #expect(LimitDisplay.estimated(42, resetsAt: reset).remainingFraction == 0.58)
    #expect(AppConstants.staleLimitsAge == 30 * 60)
}

/// Ruling R9: a corrupt reading never invents a level ("RESIDUO 100%" from a negative used share).
@Test func negativeOrNonFiniteUsedIsUnavailable() {
    let reset = now.addingTimeInterval(3600)
    for used in [-5, -0.1, .nan, .infinity, -.infinity] as [Double] {
        let fresh = DashboardStateBuilder.display(
            for: window(used, minutes: 300, resetsAt: reset), observedAt: now, recentEffectiveTokens: 7, now: now
        )
        #expect(fresh == .unavailable(recentEffectiveTokens: 7), "used \(used)")
        let old = DashboardStateBuilder.display(
            for: window(used, minutes: 300, resetsAt: reset),
            observedAt: now.addingTimeInterval(-AppConstants.staleLimitsAge - 1), recentEffectiveTokens: 7, now: now
        )
        #expect(old == .unavailable(recentEffectiveTokens: 7), "used \(used)")
    }
}

/// Ruling R9: over quota is real (API utilization can pass 100): kept, so the card truthfully reads "RESIDUO 0%".
@Test func overHundredUsedShowsZeroRemaining() {
    let reset = now.addingTimeInterval(3600)
    let display = DashboardStateBuilder.display(
        for: window(112, minutes: 300, resetsAt: reset), observedAt: now, recentEffectiveTokens: 0, now: now
    )
    #expect(display == .official(112, resetsAt: reset))
    #expect(display.remainingPercent == 0)
    #expect(LimitValueFormatter.remaining(display, estimatedPrefix: "~") == "0%")
    let edges = [0, 100].map {
        DashboardStateBuilder.display(for: window($0, minutes: 300, resetsAt: reset), observedAt: now, recentEffectiveTokens: 0, now: now)
    }
    #expect(edges == [.official(0, resetsAt: reset), .official(100, resetsAt: reset)])
}

@Test func missingClaudeLimitsShowUnavailableWithRecentTokens() throws {
    let store = try UsageStore(inMemory: ())
    try store.insert([
        record("a", at: now.addingTimeInterval(-3600), output: 10),
        record("b", at: now.addingTimeInterval(-7200), output: 20),
        record("c", at: now.addingTimeInterval(-3 * 3600), output: 30),
        record("old", at: now.addingTimeInterval(-6 * 3600), output: 1000),
    ])
    let state = try DashboardStateBuilder(store: store, calendar: rome).build(sessions: [], now: now)
    let claude = try #require(state.limits[.claude])
    #expect(claude.fiveHour == .unavailable(recentEffectiveTokens: 60))
    #expect(claude.weekly == .unavailable(recentEffectiveTokens: 1060))
    #expect(state.limits[.codex] != nil)
}

@Test func buildUsesStoredLimits() throws {
    let store = try UsageStore(inMemory: ())
    let reset = now.addingTimeInterval(3600)
    try store.saveReading(ProviderLimits(
        provider: .codex, fiveHour: window(10, minutes: 300, resetsAt: reset), weekly: nil, observedAt: now
    ))
    let state = try DashboardStateBuilder(store: store, calendar: rome).build(sessions: [], now: now)
    #expect(state.limits[.codex]?.fiveHour == .official(10, resetsAt: reset))
    #expect(state.limits[.codex]?.weekly == .unavailable(recentEffectiveTokens: 0))
}

@Test func windowTheReadingSaysIsNotOfferedShowsAsNotOffered() throws {
    let store = try UsageStore(inMemory: ())
    let reset = now.addingTimeInterval(86400)
    try store.saveReading(ProviderLimits(
        provider: .codex, fiveHour: nil, weekly: window(20, minutes: 10080, resetsAt: reset), observedAt: now,
        source: .codexAppServer, windowsNotOffered: [.fiveHour]
    ))
    let state = try DashboardStateBuilder(store: store, calendar: rome).build(sessions: [], now: now)
    #expect(state.limits[.codex]?.fiveHour == .notOffered)
    #expect(state.limits[.codex]?.weekly == .official(20, resetsAt: reset))
    #expect(state.limits[.codex]?.fiveHour.hasReading == false)
    #expect(state.limits[.codex]?.fiveHour.remainingPercent == nil)
}

@Test func readingSavedBeforeNotOfferedExistedDecodesWithoutIt() throws {
    let json = #"{"provider":"codex","observedAt":1,"fiveHour":null,"weekly":null,"source":"codexAppServer"}"#
    let limits = try JSONDecoder().decode(ProviderLimits.self, from: Data(json.utf8))
    #expect(limits.windowsNotOffered == nil)
}

@Test func buildCountsWaitingAndWorking() throws {
    let store = try UsageStore(inMemory: ())
    let sessions = [
        session("1", .waiting(.permission, since: now)),
        session("2", .ready(since: now)),
        session("3", .working(since: now)),
        session("4", .idle(since: now)),
    ]
    let state = try DashboardStateBuilder(store: store, calendar: rome).build(sessions: sessions, now: now)
    #expect(state.waitingCount == 1)
    #expect(state.readyCount == 1)
    #expect(state.workingCount == 1)
    #expect(state.sessions == sessions)
    #expect(state.ingestionError == nil)
}

@Test func countsSkipSessionsWhoseProcessEndedLikeTheZoneHeader() throws {
    var deadReady = session("dead", .ready(since: now))
    deadReady.liveness = .noProcess(since: now)
    var deadWaiting = session("gone", .waiting(.question, since: now))
    deadWaiting.liveness = .noProcess(since: now)
    let sessions = [deadReady, deadWaiting, session("live", .ready(since: now))]

    let state = DashboardStateBuilder.build(sessions: sessions, figures: ArchiveFigures(daily: [], topProjectsToday: [], limits: [:], recentTokens: [:]), now: now)

    let groups = SessionGroups.make(state.sessions, now: now)
    #expect(state.readyCount == groups.ready.count)
    #expect(state.readyCount == 1)
    #expect(state.waitingCount == groups.requests.count)
    #expect(state.waitingCount == 0)
}

@Test func buildHasFourteenDailyBucketsAndTodayTotal() throws {
    let store = try UsageStore(inMemory: ())
    try store.insert([
        record("t1", at: now.addingTimeInterval(-3600), output: 7, project: "x"),
        record("t2", at: now.addingTimeInterval(-1800), output: 3, project: "y"),
        record("y1", at: now.addingTimeInterval(-24 * 3600), output: 100),
    ])
    let state = try DashboardStateBuilder(store: store, calendar: rome).build(sessions: [], now: now)
    #expect(state.daily.count == AppConstants.statsDays)
    #expect(state.todayTotal == 10)
    #expect(state.topProjectsToday.first?.project == "x")
}

@Test func sortOrderWaitingReadyWorkingIdle() throws {
    let store = try UsageStore(inMemory: ())
    let sessions = [
        session("idle", .idle(since: now)),
        session("working", .working(since: now)),
        session("failed", .failed(since: now.addingTimeInterval(-5))),
        session("ready", .ready(since: now)),
        session("waitNew", .waiting(.question, since: now)),
        session("waitOld", .waiting(.permission, since: now.addingTimeInterval(-60))),
        session("unknown", .unknown(since: now.addingTimeInterval(-9))),
    ]
    let state = try DashboardStateBuilder(store: store, calendar: rome).build(sessions: sessions, now: now)
    #expect(state.sessions.map(\.sessionId) == ["waitOld", "waitNew", "ready", "working", "idle", "failed", "unknown"])
    #expect(state.waitingCount == 2)
    #expect(state.readyCount == 1)
    #expect(state.workingCount == 1)
}

@Test func snapshotNewFieldsDefault() {
    let snapshot = session("1", .idle(since: now))
    #expect(snapshot.liveness == .unknown)
    #expect(snapshot.freshness == .fresh)
    #expect(snapshot.name == nil && snapshot.cwd == nil && snapshot.pid == nil)
    #expect(!snapshot.waitObservedOnly)
}

@Test func disabledSourcesThreadThroughTheBuilder() {
    let reset = now.addingTimeInterval(3600)
    let fetch = ProviderLimits(
        provider: .codex, fiveHour: window(10, minutes: 300, resetsAt: reset), weekly: nil, observedAt: now, source: .codexAppServer
    )
    let rollout = ProviderLimits(
        provider: .codex, fiveHour: window(50, minutes: 300, resetsAt: reset), weekly: nil,
        observedAt: now.addingTimeInterval(-60), source: .codexRollout
    )
    var figures = ArchiveFigures.none
    figures.limits[.codex] = [fetch, rollout]
    let all = DashboardStateBuilder.build(sessions: [], figures: figures, now: now)
    #expect(all.limits[.codex]?.source == .codexAppServer)
    let anthropicOff = DashboardStateBuilder.build(sessions: [], figures: figures, now: now, disabledSources: [.anthropicAPI])
    #expect(anthropicOff.limits[.codex]?.source == .codexAppServer)
    let codexOff = DashboardStateBuilder.build(sessions: [], figures: figures, now: now, disabledSources: [.codexAppServer])
    #expect(codexOff.limits[.codex]?.source == .codexRollout)
}

// MARK: Model groups (Antigravity)

private func antigravityReading(observedAt: Date, resetsAt: Date) -> ProviderLimits {
    let gemini = QuotaGroupReading(
        name: "Gemini Models", fiveHour: window(20, minutes: 300, resetsAt: resetsAt),
        weekly: window(50, minutes: 10_080, resetsAt: resetsAt)
    )
    let other = QuotaGroupReading(name: "Claude and GPT Models", fiveHour: nil, weekly: window(0, minutes: 10_080, resetsAt: resetsAt))
    return ProviderLimits(
        provider: .antigravity, fiveHour: gemini.fiveHour, weekly: gemini.weekly, observedAt: observedAt,
        source: .antigravityCLI, groups: [gemini, other]
    )
}

/// Group windows go through the same display rule as the primary windows: an old reading is an estimate.
@Test func groupsDisplayFollowStaleRules() throws {
    let reset = now.addingTimeInterval(3 * 3600)
    var figures = ArchiveFigures.none
    figures.limits[.antigravity] = [antigravityReading(observedAt: now.addingTimeInterval(-AppConstants.staleLimitsAge - 1), resetsAt: reset)]
    let display = try #require(DashboardStateBuilder.build(sessions: [], figures: figures, now: now).limits[.antigravity])
    #expect(display.groups == [
        QuotaGroupDisplay(name: "Gemini Models", fiveHour: .estimated(20, resetsAt: reset), weekly: .estimated(50, resetsAt: reset)),
        QuotaGroupDisplay(name: "Claude and GPT Models", fiveHour: .unavailable(recentEffectiveTokens: 0), weekly: .estimated(0, resetsAt: reset)),
    ])
    #expect(display.groupsAfterPrimary.map(\.name) == ["Claude and GPT Models"])
    // More than one group: the ring's group is named, so the ring is attributable.
    #expect(display.primaryGroupName == "Gemini Models")

    figures.limits[.antigravity] = [antigravityReading(observedAt: now, resetsAt: reset)]
    let fresh = try #require(DashboardStateBuilder.build(sessions: [], figures: figures, now: now).limits[.antigravity])
    #expect(fresh.groups.first?.weekly == .official(50, resetsAt: reset))
    #expect(fresh.groups.last?.weekly == .official(0, resetsAt: reset))
}

/// A single group needs no name: the card's header already says whose quota it is.
@Test func singleGroupIsNotNamed() throws {
    let reset = now.addingTimeInterval(3600)
    let gemini = QuotaGroupReading(name: "Gemini Models", fiveHour: nil, weekly: window(10, minutes: 10_080, resetsAt: reset))
    var figures = ArchiveFigures.none
    figures.limits[.antigravity] = [ProviderLimits(
        provider: .antigravity, fiveHour: nil, weekly: gemini.weekly, observedAt: now, source: .antigravityCLI, groups: [gemini]
    )]
    let display = try #require(DashboardStateBuilder.build(sessions: [], figures: figures, now: now).limits[.antigravity])
    #expect(display.groups.map(\.name) == ["Gemini Models"])
    #expect(display.primaryGroupName == nil)
}

/// Claude and Codex readings carry no groups; neither does a saved Antigravity row from before groups.
@Test func claudeAndCodexHaveNoGroups() throws {
    let reset = now.addingTimeInterval(3600)
    var figures = ArchiveFigures.none
    figures.limits[.claude] = [ProviderLimits(
        provider: .claude, fiveHour: window(10, minutes: 300, resetsAt: reset), weekly: nil, observedAt: now, source: .anthropicAPI
    )]
    figures.limits[.codex] = [ProviderLimits(
        provider: .codex, fiveHour: window(10, minutes: 300, resetsAt: reset), weekly: nil, observedAt: now, source: .codexAppServer
    )]
    figures.limits[.antigravity] = [ProviderLimits(
        provider: .antigravity, fiveHour: nil, weekly: window(10, minutes: 10_080, resetsAt: reset), observedAt: now,
        source: .antigravityCLI
    )]
    let state = DashboardStateBuilder.build(sessions: [], figures: figures, now: now)
    for provider in Provider.allCases {
        let display = try #require(state.limits[provider])
        #expect(display.groups.isEmpty, "\(provider)")
        #expect(display.groupsAfterPrimary.isEmpty, "\(provider)")
        #expect(display.primaryGroupName == nil, "\(provider)")
    }
}

/// L4: a window never used (Antigravity sends `reset_time` "1970-01-01T00:00:00Z") has not started: its remaining
/// share shows, never "awaiting update", never an estimate however old the reading. Any reset before 2000-01-01 counts.
@Test func windowWithAResetBefore2000IsNotYetUsed() {
    let epoch = Date(timeIntervalSince1970: 0)
    let lateNineties = rome.date(from: DateComponents(year: 1999, month: 12, day: 31, hour: 23))!
    let old = now.addingTimeInterval(-AppConstants.staleLimitsAge - 3600)
    for reset in [epoch, lateNineties, Date(timeIntervalSince1970: -1)] {
        for observedAt in [now, old] {
            let display = DashboardStateBuilder.display(
                for: window(0, minutes: 300, resetsAt: reset), observedAt: observedAt, recentEffectiveTokens: 0, now: now
            )
            #expect(display == .notYetUsed(0), "\(reset) \(observedAt)")
            #expect(display.remainingPercent == 100)
            #expect(display.hasReading)
            #expect(LimitValueFormatter.remaining(display, estimatedPrefix: "~") == "100%")
        }
    }
    // A corrupt share stays unavailable; a reset from 2000 on follows the usual rules.
    #expect(DashboardStateBuilder.display(for: window(-1, minutes: 300, resetsAt: epoch), observedAt: now, recentEffectiveTokens: 3, now: now)
        == .unavailable(recentEffectiveTokens: 3))
    let y2k = rome.date(from: DateComponents(timeZone: TimeZone(identifier: "UTC"), year: 2000, month: 1, day: 1))!
    #expect(DashboardStateBuilder.display(for: window(0, minutes: 300, resetsAt: y2k), observedAt: now, recentEffectiveTokens: 0, now: now)
        == .resetSinceObserved(resetsAt: y2k))
}

/// L4 + L6: the real two-group response (agy 1.5.26, Antigravity 2.39): Gemini's two windows, then the unused
/// "Claude and GPT models" group at 100 % and not yet used, never awaiting an update.
@Test func realTwoGroupResponseShowsTheUnusedGroupAsNotYetUsed() throws {
    let url = try #require(Bundle.module.url(forResource: "usage-2.39-two-groups-real", withExtension: "json", subdirectory: "Fixtures/antigravity"))
    let readAt = rome.date(from: DateComponents(timeZone: TimeZone(identifier: "UTC"), year: 2026, month: 12, day: 10, hour: 9, minute: 40))!
    let reading = try #require(try AntigravityUsageDecoder.limits(from: Data(contentsOf: url), observedAt: readAt))
    var figures = ArchiveFigures.none
    figures.limits[.antigravity] = [reading]
    let display = try #require(DashboardStateBuilder.build(sessions: [], figures: figures, now: readAt).limits[.antigravity])

    #expect(display.groups.map(\.name) == ["Gemini Models", "Claude and GPT models"])
    #expect(display.primaryGroupName == "Gemini Models")
    let fiveHourReset = try #require(TimestampParser.parse("2026-12-10T14:27:44Z"))
    let weeklyReset = try #require(TimestampParser.parse("2026-12-17T09:27:44Z"))
    guard case .official(let fiveHourUsed, fiveHourReset) = display.fiveHour,
          case .official(let weeklyUsed, weeklyReset) = display.weekly else {
        Issue.record("Gemini windows: \(display.fiveHour) \(display.weekly)")
        return
    }
    #expect(abs(fiveHourUsed - 4.0066659450531) < 1e-6)
    #expect(abs(weeklyUsed - 1.0016679763794) < 1e-6)
    #expect(display.fiveHour.remainingPercent.map { $0.rounded() } == 96)
    #expect(display.weekly.remainingPercent.map { $0.rounded() } == 99)

    let unused = try #require(display.groupsAfterPrimary.first)
    #expect(unused.fiveHour == .notYetUsed(0))
    #expect(unused.weekly == .notYetUsed(0))
    #expect(unused.weekly.remainingPercent == 100)
    // Read again a day later: still not yet used, never an estimate or "awaiting update".
    let later = try #require(DashboardStateBuilder.build(sessions: [], figures: figures, now: readAt.addingTimeInterval(86_400))
        .limits[.antigravity])
    #expect(later.groupsAfterPrimary.first?.weekly == .notYetUsed(0))
}
