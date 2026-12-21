import Foundation
import SQLite3

/// SQLite archive of token usage, file offsets and quota readings (one per provider and source).
/// All database access runs synchronously on one private serial queue.
public final class UsageStore: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.maurosala.xeneon-ai-dashboard.usage-store")
    private let connection: SQLiteConnection

    public init(databaseURL: URL) throws {
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        connection = try SQLiteConnection(path: databaseURL.path)
        try connection.execute(UsageStoreSQL.enableWAL)
        try connection.execute(UsageStoreSQL.createSchema)
        // Upgrade existing archives without discarding offsets or replaying old events.
        try connection.transaction {
            let columns = try connection.query(UsageStoreSQL.offsetColumns) { $0.text(1) }
            if !columns.contains("identity") { try connection.execute(UsageStoreSQL.addOffsetIdentity) }
            if !columns.contains("modified_ns") { try connection.execute(UsageStoreSQL.addOffsetModified) }
        }
    }

    /// Opens an existing database for reading only (the `quota` command): never creates a directory, a file or the
    /// schema, and any write throws. Opened through a `mode=ro&readonly_shm=1` URI, which writes no byte of any file; a WAL database left without its `-shm` cannot be
    /// opened that way (SQLITE_CANTOPEN), so it is opened again as immutable, which creates nothing either. A missing
    /// file throws.
    public init(readOnlyDatabaseURL url: URL) throws {
        do {
            connection = try Self.openReadOnly(url, query: UsageStoreSQL.readOnlyQuery)
        } catch let error as UsageStoreError where error.code & UsageStoreSQL.primaryResultCodeMask == SQLITE_CANTOPEN
            && FileManager.default.fileExists(atPath: url.path) {
            connection = try Self.openReadOnly(url, query: UsageStoreSQL.immutableQuery)
        }
    }

    /// SQLite opens the file lazily: the probe makes a failed open throw here, where the fallback can catch it.
    private static func openReadOnly(_ url: URL, query: String) throws -> SQLiteConnection {
        let connection = try SQLiteConnection(
            readOnlyURI: url.absoluteString + query, busyTimeout: UsageStoreSQL.busyTimeoutMilliseconds
        )
        _ = try connection.query(UsageStoreSQL.openProbe) { $0.int(0) }
        return connection
    }

    public init(inMemory: Void) throws {
        connection = try SQLiteConnection(path: UsageStoreSQL.inMemoryPath)
        try connection.execute(UsageStoreSQL.createSchema)
    }

    // MARK: Usage

    /// Inserts records in one transaction. A repeated `id` keeps the first row's metadata and the max of each token column.
    public func insert(_ records: [UsageRecord]) throws {
        guard !records.isEmpty else { return }
        try queue.sync {
            try connection.transaction {
                try connection.run(UsageStoreSQL.upsertUsage, batch: records.map(Self.parameters))
            }
        }
    }

    /// Exactly `days` buckets ending with the day of `now`, oldest first; days without data are 0.
    public func dailyEffectiveTokens(days: Int, endingAt now: Date, calendar: Calendar) throws -> [DailyTokens] {
        guard days > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: -(days - 1), to: today),
              let end = calendar.date(byAdding: .day, value: 1, to: today) else { return [] }

        var totals: [Date: [Provider: Int]] = [:]
        for entry in try entries(from: first, to: end) {
            let day = calendar.startOfDay(for: entry.timestamp)
            totals[day, default: [:]][entry.provider, default: 0] += entry.effectiveTokens
        }
        return (0..<days).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: first) else { return nil }
            let byProvider = Dictionary(uniqueKeysWithValues: Provider.allCases.map { ($0, totals[day]?[$0] ?? 0) })
            return DailyTokens(day: day, byProvider: byProvider)
        }
    }

    public func effectiveTokens(provider: Provider, since: Date) throws -> Int {
        let rows = try queue.sync {
            try connection.query(
                UsageStoreSQL.selectProviderSince,
                [.text(provider.rawValue), .real(since.timeIntervalSince1970)],
                row: Self.entry
            )
        }
        return rows.reduce(0) { $0 + $1.effectiveTokens }
    }

    /// Every project of `day` with tokens, by provider; ordered and with fractions over all providers (`TopProjects`).
    /// Not cut to a top N: hiding a provider can bring a lower project into the list.
    public func projects(on day: Date, calendar: Calendar) throws -> [ProjectShare] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }

        var byProject: [String: [Provider: Int]] = [:]
        for entry in try entries(from: start, to: end) {
            byProject[entry.project, default: [:]][entry.provider, default: 0] += entry.effectiveTokens
        }
        let shares = byProject.map { ProjectShare(project: $0.key, fraction: 0, tokensByProvider: $0.value) }
        return TopProjects.rank(shares, visible: Set(Provider.allCases), limit: .max)
    }

    /// Effective tokens of `day` per session, keyed like `SessionSnapshot.ID` ("provider:sessionId").
    public func sessionTokens(on day: Date, calendar: Calendar) throws -> [String: Int] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [:] }
        let rows = try queue.sync {
            try connection.query(
                UsageStoreSQL.selectSessionsSince,
                [.real(start.timeIntervalSince1970), .real(end.timeIntervalSince1970)],
                row: Self.sessionEntry
            )
        }
        var totals: [String: Int] = [:]
        for row in rows { totals[row.key, default: 0] += row.tokens.effectiveTotal }
        return totals
    }

    // MARK: Offsets

    public func offset(for path: String) throws -> UInt64 {
        let values = try queue.sync {
            try connection.query(UsageStoreSQL.selectOffset, [.text(path)]) { UInt64(bitPattern: $0.int(0)) }
        }
        return values.first ?? 0
    }

    /// Every stored offset by path (loaded once by ingestion, then kept in memory).
    public func allOffsets() throws -> [String: UInt64] {
        let rows = try queue.sync {
            try connection.query(UsageStoreSQL.selectAllOffsets) { ($0.text(0), UInt64(bitPattern: $0.int(1))) }
        }
        return Dictionary(rows, uniquingKeysWith: { _, last in last })
    }

    public func setOffset(_ offset: UInt64, for path: String) throws {
        try setCursor(FileCursor(offset: offset, identity: ""), for: path)
    }

    func cursors() throws -> [String: FileCursor] {
        let rows = try queue.sync {
            try connection.query(UsageStoreSQL.selectCursors) {
                ($0.text(0), FileCursor(offset: UInt64(bitPattern: $0.int(1)), identity: $0.text(2), modifiedNS: $0.int(3)))
            }
        }
        return Dictionary(uniqueKeysWithValues: rows)
    }

    func setCursor(_ cursor: FileCursor, for path: String) throws {
        try queue.sync {
            try connection.run(UsageStoreSQL.upsertOffset,
                               [.text(path), .int(Int64(bitPattern: cursor.offset)), .text(cursor.identity), .int(cursor.modifiedNS)])
        }
    }

    // MARK: Limits

    /// Keeps the reading under its own (provider, source); readings of other sources are untouched.
    public func saveReading(_ limits: ProviderLimits) throws {
        let json = String(decoding: try JSONEncoder().encode(limits), as: UTF8.self)
        try queue.sync {
            try connection.run(
                UsageStoreSQL.upsertReading,
                [.text(limits.provider.rawValue), .text(limits.quotaSource.rawValue), .text(json),
                 .real(limits.observedAt.timeIntervalSince1970)]
            )
        }
    }

    /// Every stored reading of `provider`, newest first. Without any, the old single row of the `limits` table (if
    /// there is one) is returned once, as a reading of source `unknown`.
    public func readings(for provider: Provider) throws -> [ProviderLimits] {
        let current = try decodeLimits(UsageStoreSQL.selectReadings, provider)
        return try current.isEmpty ? decodeLimits(UsageStoreSQL.selectLegacyLimits, provider) : current
    }

    private func decodeLimits(_ sql: String, _ provider: Provider) throws -> [ProviderLimits] {
        let rows = try queue.sync { try connection.query(sql, [.text(provider.rawValue)]) { $0.text(0) } }
        return try rows.map { try JSONDecoder().decode(ProviderLimits.self, from: Data($0.utf8)) }
    }

    // MARK: Quota samples

    /// Stores `sample`, then drops every sample older than `cutoff`, in one transaction.
    public func insertQuotaSample(_ sample: QuotaSample, pruningBefore cutoff: Date) throws {
        try queue.sync {
            try connection.transaction {
                try connection.run(
                    UsageStoreSQL.insertQuotaSample,
                    [.text(sample.provider.rawValue), .text(sample.window.rawValue), .real(sample.usedPercent),
                     .real(sample.observedAt.timeIntervalSince1970)]
                )
                try connection.run(UsageStoreSQL.pruneQuotaSamples, [.real(cutoff.timeIntervalSince1970)])
            }
        }
    }

    /// Every stored sample observed at or after `since`, oldest first. A row of an unknown provider or window is skipped.
    public func quotaSamples(since: Date) throws -> [QuotaSample] {
        let rows = try queue.sync {
            try connection.query(UsageStoreSQL.selectQuotaSamples, [.real(since.timeIntervalSince1970)], row: Self.quotaSample)
        }
        return rows.compactMap { $0 }
    }

    // MARK: Row mapping

    private static func quotaSample(_ row: SQLiteConnection.Row) -> QuotaSample? {
        guard let provider = Provider(rawValue: row.text(0)), let window = LimitWindowKind(rawValue: row.text(1)) else {
            return nil
        }
        return QuotaSample(
            provider: provider, window: window, usedPercent: row.real(2), observedAt: Date(timeIntervalSince1970: row.real(3))
        )
    }

    private struct Entry {
        let provider: Provider
        let project: String
        let timestamp: Date
        let tokens: TokenUsage
        var effectiveTokens: Int { tokens.effectiveTotal }
    }

    private func entries(from start: Date, to end: Date) throws -> [Entry] {
        try queue.sync {
            try connection.query(
                UsageStoreSQL.selectSince,
                [.real(start.timeIntervalSince1970), .real(end.timeIntervalSince1970)],
                row: Self.entry
            )
        }
    }

    private static func sessionEntry(_ row: SQLiteConnection.Row) -> (key: String, tokens: TokenUsage) {
        (
            key: "\(row.text(0)):\(row.text(1))",
            tokens: TokenUsage(
                input: Int(row.int(2)), cacheCreation: Int(row.int(3)), cacheRead: Int(row.int(4)),
                output: Int(row.int(5)), reasoning: Int(row.int(6))
            )
        )
    }

    private static func entry(_ row: SQLiteConnection.Row) -> Entry {
        Entry(
            provider: Provider(rawValue: row.text(0)) ?? .claude,
            project: row.text(1),
            timestamp: Date(timeIntervalSince1970: row.real(2)),
            tokens: TokenUsage(
                input: Int(row.int(3)), cacheCreation: Int(row.int(4)), cacheRead: Int(row.int(5)),
                output: Int(row.int(6)), reasoning: Int(row.int(7))
            )
        )
    }

    private static func parameters(_ record: UsageRecord) -> [SQLValue] {
        [
            .text(record.id), .text(record.provider.rawValue), .text(record.sessionId), .text(record.project),
            .real(record.timestamp.timeIntervalSince1970),
            .int(Int64(record.tokens.input)), .int(Int64(record.tokens.cacheCreation)),
            .int(Int64(record.tokens.cacheRead)), .int(Int64(record.tokens.output)),
            .int(Int64(record.tokens.reasoning)),
        ]
    }
}
