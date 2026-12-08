import Foundation

/// SQLite archive of token usage, file offsets and quota readings (one per provider and source).
/// All database access runs synchronously on one private serial queue.
public final class UsageStore: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.maurosala.edge-dashboard.usage-store")
    private let connection: SQLiteConnection

    public init(databaseURL: URL) throws {
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        connection = try SQLiteConnection(path: databaseURL.path)
        try connection.execute(UsageStoreSQL.enableWAL)
        try connection.execute(UsageStoreSQL.createSchema)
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

    /// Projects of `day` by effective tokens, descending; fraction is relative to the day's total (all projects).
    public func topProjects(on day: Date, calendar: Calendar, limit: Int) throws -> [ProjectShare] {
        let start = calendar.startOfDay(for: day)
        guard limit > 0, let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }

        var byProject: [String: Int] = [:]
        for entry in try entries(from: start, to: end) {
            byProject[entry.project, default: 0] += entry.effectiveTokens
        }
        let dayTotal = byProject.values.reduce(0, +)
        guard dayTotal > 0 else { return [] }

        return byProject
            .filter { $0.value > 0 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .map { ProjectShare(project: $0.key, fraction: Double($0.value) / Double(dayTotal)) }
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
        try queue.sync {
            try connection.run(UsageStoreSQL.upsertOffset, [.text(path), .int(Int64(bitPattern: offset))])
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

    /// Writes the single merged row of the old `limits` table, as the previous version did (for migration tests).
    func saveLegacyLimits(_ limits: ProviderLimits) throws {
        let json = String(decoding: try JSONEncoder().encode(limits), as: UTF8.self)
        try queue.sync {
            try connection.run(
                UsageStoreSQL.upsertLegacyLimits,
                [.text(limits.provider.rawValue), .text(json), .real(limits.observedAt.timeIntervalSince1970)]
            )
        }
    }

    private func decodeLimits(_ sql: String, _ provider: Provider) throws -> [ProviderLimits] {
        let rows = try queue.sync { try connection.query(sql, [.text(provider.rawValue)]) { $0.text(0) } }
        return try rows.map { try JSONDecoder().decode(ProviderLimits.self, from: Data($0.utf8)) }
    }

    // MARK: Row mapping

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
