import Foundation
import Testing
@testable import DashboardCore

private let rome: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    rome.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private func record(
    _ id: String,
    provider: Provider = .claude,
    project: String = "p",
    at timestamp: Date,
    input: Int = 0,
    cacheCreation: Int = 0,
    cacheRead: Int = 0,
    output: Int = 0,
    reasoning: Int = 0
) -> UsageRecord {
    UsageRecord(
        id: id, provider: provider, sessionId: "s", project: project, timestamp: timestamp,
        tokens: TokenUsage(input: input, cacheCreation: cacheCreation, cacheRead: cacheRead, output: output, reasoning: reasoning)
    )
}

private func total(_ store: UsageStore, _ provider: Provider = .claude) throws -> Int {
    try store.effectiveTokens(provider: provider, since: .distantPast)
}

@Test func insertingSameIdTwiceStoresOnce() throws {
    let store = try UsageStore(inMemory: ())
    let r = record("a", at: date(2026, 3, 10), input: 5, output: 7)
    try store.insert([r, r])
    try store.insert([r])
    #expect(try total(store) == 12)
}

@Test func duplicateIdKeepsMaxOfEachTokenColumn() throws {
    let when = date(2026, 3, 10)
    let partial = record("m", at: when, input: 2, cacheCreation: 1677, cacheRead: 100, output: 10, reasoning: 3)
    let full = record("m", at: when, input: 2, cacheCreation: 1677, cacheRead: 166_237, output: 421, reasoning: 219)

    for order in [[partial, full], [full, partial]] {
        let store = try UsageStore(inMemory: ())
        for item in order { try store.insert([item]) }
        #expect(try total(store) == 2 + 1677 + 421)
    }
}

@Test func duplicateIdKeepsFirstRowMetadata() throws {
    let store = try UsageStore(inMemory: ())
    let day1 = date(2026, 3, 10)
    try store.insert([record("m", project: "first", at: day1, output: 1)])
    try store.insert([record("m", project: "second", at: date(2026, 3, 11), output: 9)])
    let shares = try store.projects(on: day1, calendar: rome)
    #expect(shares.map(\.project) == ["first"])
    #expect(shares.map(\.fraction) == [1])
}

@Test func dailyTokensFillsMissingDaysWithZero() throws {
    let store = try UsageStore(inMemory: ())
    let now = date(2026, 3, 14, 18)
    try store.insert([
        record("a", at: date(2026, 3, 14, 9), input: 10, output: 5),
        record("b", provider: .codex, at: date(2026, 3, 12, 9), output: 7),
        record("old", at: date(2026, 2, 1), output: 999),
    ])
    let days = try store.dailyEffectiveTokens(days: 14, endingAt: now, calendar: rome)
    #expect(days.count == 14)
    #expect(days.last?.day == rome.startOfDay(for: now))
    #expect(days.first?.day == rome.startOfDay(for: date(2026, 3, 1)))
    #expect(days.last?.byProvider[.claude] == 15)
    #expect(days[11].byProvider[.codex] == 7)
    #expect(days[0].byProvider[.claude] == 0)
    #expect(days[0].byProvider[.codex] == 0)
    #expect(zip(days, days.dropFirst()).allSatisfy { $0.day < $1.day })
}

@Test func dayBoundaryUsesLocalCalendar() throws {
    let store = try UsageStore(inMemory: ())
    try store.insert([
        record("late", at: date(2026, 5, 10, 23, 30), output: 1),
        record("early", at: date(2026, 5, 11, 0, 30), output: 2),
    ])
    let days = try store.dailyEffectiveTokens(days: 2, endingAt: date(2026, 5, 11, 12), calendar: rome)
    #expect(days[0].byProvider[.claude] == 1)
    #expect(days[1].byProvider[.claude] == 2)
}

@Test func dstDayIsSingleBucket() throws {
    let store = try UsageStore(inMemory: ())
    try store.insert([
        record("a", at: date(2026, 3, 29, 1, 30), output: 3),
        record("b", at: date(2026, 3, 29, 3, 30), output: 4),
    ])
    let days = try store.dailyEffectiveTokens(days: 3, endingAt: date(2026, 3, 29, 20), calendar: rome)
    #expect(days.count == 3)
    #expect(days[2].byProvider[.claude] == 7)
    #expect(days[1].byProvider[.claude] == 0)
}

@Test func effectiveTokensCountsOnlyProviderSinceDate() throws {
    let store = try UsageStore(inMemory: ())
    try store.insert([
        record("a", at: date(2026, 3, 10, 8), input: 1, output: 2),
        record("b", at: date(2026, 3, 10, 12), input: 10, cacheRead: 5000, output: 20),
        record("c", provider: .codex, at: date(2026, 3, 10, 12), output: 100),
    ])
    #expect(try store.effectiveTokens(provider: .claude, since: date(2026, 3, 10, 10)) == 30)
    #expect(try store.effectiveTokens(provider: .claude, since: date(2026, 3, 10, 8)) == 33)
}

@Test func effectiveTokensAgreeWithTokenUsageEffectiveTotal() throws {
    let store = try UsageStore(inMemory: ())
    let usage = TokenUsage(input: 2, cacheCreation: 1677, cacheRead: 166_237, output: 421, reasoning: 219)
    try store.insert([UsageRecord(id: "x", provider: .claude, sessionId: "s", project: "p", timestamp: date(2026, 3, 10), tokens: usage)])
    #expect(try total(store) == usage.effectiveTotal)
}

@Test func topProjectsFractionsSumToAtMostOne() throws {
    let store = try UsageStore(inMemory: ())
    let day = date(2026, 3, 10)
    try store.insert([
        record("a", project: "big", at: day, output: 60),
        record("b", project: "mid", at: day, output: 30),
        record("c", project: "small", at: day, output: 6),
        record("d", project: "tiny", at: day, output: 4),
        record("e", project: "other-day", at: date(2026, 3, 11), output: 500),
    ])
    let shares = try store.projects(on: day, calendar: rome)
    #expect(shares.map(\.project) == ["big", "mid", "small", "tiny"])
    #expect(shares.map(\.fraction) == [0.6, 0.3, 0.06, 0.04])
    #expect(shares.reduce(0) { $0 + $1.fraction } <= 1.0 + 1e-9)
}

@Test func topProjectsEmptyWhenDayTotalIsZero() throws {
    let store = try UsageStore(inMemory: ())
    let day = date(2026, 3, 10)
    try store.insert([record("a", at: day, cacheRead: 999)])
    #expect(try store.projects(on: day, calendar: rome).isEmpty)
    #expect(try store.projects(on: date(2026, 3, 20), calendar: rome).isEmpty)
}

@Test func offsetsAndLimitsRoundTrip() throws {
    let store = try UsageStore(inMemory: ())
    #expect(try store.offset(for: "/a.jsonl") == 0)
    try store.setOffset(5_000_000_000, for: "/a.jsonl")
    try store.setOffset(6_000_000_000, for: "/a.jsonl")
    #expect(try store.offset(for: "/a.jsonl") == 6_000_000_000)
    #expect(try store.offset(for: "/b.jsonl") == 0)

    #expect(try store.readings(for: .claude).isEmpty)
    let limits = ProviderLimits(
        provider: .claude,
        fiveHour: LimitWindow(usedPercent: 42.5, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 1_800_000_000)),
        weekly: nil,
        observedAt: Date(timeIntervalSince1970: 1_799_990_000)
    )
    try store.saveReading(limits)
    #expect(try store.readings(for: .claude) == [limits])
    #expect(try store.readings(for: .codex).isEmpty)

    let newer = ProviderLimits(provider: .claude, fiveHour: nil, weekly: nil, observedAt: Date(timeIntervalSince1970: 1_800_000_100))
    try store.saveReading(newer)
    #expect(try store.readings(for: .claude) == [newer])
}

@Test func readingsAreKeptPerSourceAndNeverMerged() throws {
    let store = try UsageStore(inMemory: ())
    let early = Date(timeIntervalSince1970: 1_800_000_000)
    func reading(_ source: QuotaSource, used: Double, at date: Date) -> ProviderLimits {
        ProviderLimits(
            provider: .claude,
            fiveHour: LimitWindow(usedPercent: used, windowMinutes: 300, resetsAt: early.addingTimeInterval(3600)),
            weekly: nil, observedAt: date, source: source
        )
    }
    let statusLine = reading(.statusLine, used: 10, at: early)
    let api = reading(.anthropicAPI, used: 20, at: early.addingTimeInterval(-60))
    try store.saveReading(statusLine)
    try store.saveReading(api)
    #expect(Set(try store.readings(for: .claude).map(\.quotaSource)) == [.statusLine, .anthropicAPI])

    try store.saveReading(reading(.statusLine, used: 99, at: early.addingTimeInterval(-600)))
    #expect(try store.readings(for: .claude).contains(statusLine))
}

/// Writes the single merged row of the old `limits` table, as the previous version did.
private func writeLegacyLimits(_ limits: ProviderLimits, to url: URL) throws {
    let json = String(decoding: try JSONEncoder().encode(limits), as: UTF8.self)
    try SQLiteConnection(path: url.path).run(
        "INSERT INTO limits(provider, json, observed_at) VALUES(?, ?, ?)",
        [.text(limits.provider.rawValue), .text(json), .real(limits.observedAt.timeIntervalSince1970)]
    )
}

@Test func legacyLimitsRowReadAsUnknownSource() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("legacy-\(UUID().uuidString).sqlite")
    defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
    let store = try UsageStore(databaseURL: url)
    let legacy = ProviderLimits(
        provider: .claude,
        fiveHour: LimitWindow(usedPercent: 30, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 1_800_000_000)),
        weekly: nil, observedAt: Date(timeIntervalSince1970: 1_799_990_000)
    )
    try writeLegacyLimits(legacy, to: url)
    let readings = try store.readings(for: .claude)
    #expect(readings == [legacy])
    #expect(readings.first?.quotaSource == .unknown)

    let current = ProviderLimits(
        provider: .claude, fiveHour: legacy.fiveHour, weekly: nil, observedAt: legacy.observedAt, source: .statusLine
    )
    try store.saveReading(current)
    #expect(try store.readings(for: .claude) == [current])
}

@Test func legacyJSONWithoutSourceDecodesAsNil() throws {
    let json = #"{"provider":"claude","observedAt":1,"fiveHour":null,"weekly":null}"#
    let limits = try JSONDecoder().decode(ProviderLimits.self, from: Data(json.utf8))
    #expect(limits.source == nil)
    #expect(limits.quotaSource == .unknown)
}

@Test func fileDatabasePersistsAcrossReopen() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("usage-\(UUID().uuidString).sqlite")
    defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
    do {
        let store = try UsageStore(databaseURL: url)
        try store.insert([record("a", at: date(2026, 3, 10), output: 8)])
    }
    let reopened = try UsageStore(databaseURL: url)
    #expect(try total(reopened) == 8)
}

@Test func projectsKeepTokensPerProvider() throws {
    let store = try UsageStore(inMemory: ())
    let day = date(2026, 3, 10)
    try store.insert([
        record("a", project: "mixed", at: day, output: 30),
        UsageRecord(id: "b", provider: .codex, sessionId: "s", project: "mixed", timestamp: day, tokens: TokenUsage(output: 10)),
    ])
    let shares = try store.projects(on: day, calendar: rome)
    #expect(shares == [ProjectShare(project: "mixed", fraction: 1, tokensByProvider: [.claude: 30, .codex: 10])])
}

@Test func quotaSamplesRoundTripAndPrune() throws {
    let store = try UsageStore(inMemory: ())
    let now = date(2026, 12, 10)
    let cutoff = now.addingTimeInterval(-AppConstants.quotaSampleRetention)
    let old = QuotaSample(provider: .claude, window: .fiveHour, usedPercent: 5, observedAt: now.addingTimeInterval(-25 * 3600))
    let recent = QuotaSample(provider: .codex, window: .weekly, usedPercent: 40, observedAt: now.addingTimeInterval(-3600))
    let latest = QuotaSample(provider: .claude, window: .fiveHour, usedPercent: 12, observedAt: now)

    try store.insertQuotaSample(old, pruningBefore: cutoff)
    try store.insertQuotaSample(recent, pruningBefore: cutoff)
    try store.insertQuotaSample(latest, pruningBefore: cutoff)

    let stored = try store.quotaSamples(since: .distantPast)
    #expect(stored.count == 2)
    #expect(Set(stored.map(\.usedPercent)) == [40, 12])
    #expect(stored.contains(recent) && stored.contains(latest))
}

// MARK: Read-only open (the `quota` command)

private func readOnlyFixtureReading() -> ProviderLimits {
    ProviderLimits(
        provider: .codex,
        fiveHour: LimitWindow(usedPercent: 44, windowMinutes: 300, resetsAt: Date(timeIntervalSince1970: 1_800_000_000)),
        weekly: nil, observedAt: Date(timeIntervalSince1970: 1_799_990_000), source: .codexAppServer
    )
}

private func temporaryDatabaseURL() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("readonly-\(UUID().uuidString).sqlite")
}

private func removeDatabase(_ url: URL) {
    for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
}

@Test func readOnlyOpenReadsWhatTheWriterStored() throws {
    let url = temporaryDatabaseURL()
    defer { removeDatabase(url) }
    let writer = try UsageStore(databaseURL: url)
    try writer.saveReading(readOnlyFixtureReading())

    let reader = try UsageStore(readOnlyDatabaseURL: url)
    #expect(try reader.readings(for: .codex) == [readOnlyFixtureReading()])
    withExtendedLifetime(writer) {}
}

@Test func readOnlyOpenReadsAWALDatabaseWithoutShm() throws {
    let url = temporaryDatabaseURL()
    defer { removeDatabase(url) }
    do {
        let writer = try UsageStore(databaseURL: url)
        try writer.saveReading(readOnlyFixtureReading())
    }
    try? FileManager.default.removeItem(atPath: url.path + "-shm")

    let reader = try UsageStore(readOnlyDatabaseURL: url)
    #expect(try reader.readings(for: .codex) == [readOnlyFixtureReading()])
    #expect(!FileManager.default.fileExists(atPath: url.path + "-shm"))
}

@Test func readOnlyOpenOfAMissingFileThrowsAndCreatesNothing() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("absent-\(UUID().uuidString)")
    let url = folder.appendingPathComponent("dashboard.sqlite")

    #expect(throws: UsageStoreError.self) { try UsageStore(readOnlyDatabaseURL: url) }
    #expect(!FileManager.default.fileExists(atPath: folder.path))
}

@Test func readOnlyStoreCannotWrite() throws {
    let url = temporaryDatabaseURL()
    defer { removeDatabase(url) }
    _ = try UsageStore(databaseURL: url)

    let reader = try UsageStore(readOnlyDatabaseURL: url)
    #expect(throws: UsageStoreError.self) { try reader.saveReading(readOnlyFixtureReading()) }
}
