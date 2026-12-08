/// SQL text and tuning values for the usage store. Column order in `usageColumns` is relied upon by the row readers.
enum UsageStoreSQL {
    static let inMemoryPath = ":memory:"
    static let busyTimeoutMilliseconds: Int32 = 5_000

    static let enableWAL = "PRAGMA journal_mode=WAL"

    static let createSchema = """
    CREATE TABLE IF NOT EXISTS usage(
        id TEXT PRIMARY KEY, provider TEXT NOT NULL, session_id TEXT NOT NULL, project TEXT NOT NULL,
        ts REAL NOT NULL, input INT NOT NULL, cache_creation INT NOT NULL, cache_read INT NOT NULL,
        output INT NOT NULL, reasoning INT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS usage_ts ON usage(ts);
    CREATE TABLE IF NOT EXISTS file_offsets(path TEXT PRIMARY KEY, offset INT NOT NULL);
    CREATE TABLE IF NOT EXISTS limits(provider TEXT PRIMARY KEY, json TEXT NOT NULL, observed_at REAL NOT NULL);
    CREATE TABLE IF NOT EXISTS limit_readings(
        provider TEXT NOT NULL, source TEXT NOT NULL, json TEXT NOT NULL, observed_at REAL NOT NULL,
        PRIMARY KEY(provider, source)
    );
    """

    static let begin = "BEGIN IMMEDIATE"
    static let commit = "COMMIT"
    static let rollback = "ROLLBACK"

    /// Same message may appear on several transcript lines, earlier ones with partial counts:
    /// keep the first row's metadata and the maximum of each token column.
    static let upsertUsage = """
    INSERT INTO usage(id, provider, session_id, project, ts, input, cache_creation, cache_read, output, reasoning)
    VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ON CONFLICT(id) DO UPDATE SET
        input = MAX(input, excluded.input),
        cache_creation = MAX(cache_creation, excluded.cache_creation),
        cache_read = MAX(cache_read, excluded.cache_read),
        output = MAX(output, excluded.output),
        reasoning = MAX(reasoning, excluded.reasoning)
    """

    /// Token columns are read raw and summed through `TokenUsage.effectiveTotal` (single source of the formula).
    static let selectSince = """
    SELECT provider, project, ts, input, cache_creation, cache_read, output, reasoning
    FROM usage WHERE ts >= ? AND ts < ?
    """
    static let selectProviderSince = """
    SELECT provider, project, ts, input, cache_creation, cache_read, output, reasoning
    FROM usage WHERE provider = ? AND ts >= ?
    """

    static let selectOffset = "SELECT offset FROM file_offsets WHERE path = ?"
    static let selectAllOffsets = "SELECT path, offset FROM file_offsets"
    static let upsertOffset = """
    INSERT INTO file_offsets(path, offset) VALUES(?, ?)
    ON CONFLICT(path) DO UPDATE SET offset = excluded.offset
    """

    /// One row per (provider, source). An older observation never overwrites a newer one of the same source.
    static let upsertReading = """
    INSERT INTO limit_readings(provider, source, json, observed_at) VALUES(?, ?, ?, ?)
    ON CONFLICT(provider, source) DO UPDATE SET json = excluded.json, observed_at = excluded.observed_at
    WHERE excluded.observed_at >= limit_readings.observed_at
    """
    static let selectReadings = "SELECT json FROM limit_readings WHERE provider = ? ORDER BY observed_at DESC"

    /// The table of the single merged row per provider, from before sources existed. Read-only now; never dropped.
    static let upsertLegacyLimits = """
    INSERT INTO limits(provider, json, observed_at) VALUES(?, ?, ?)
    ON CONFLICT(provider) DO UPDATE SET json = excluded.json, observed_at = excluded.observed_at
    """
    static let selectLegacyLimits = "SELECT json FROM limits WHERE provider = ?"
}
