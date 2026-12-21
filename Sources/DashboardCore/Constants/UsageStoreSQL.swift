/// SQL text and tuning values for the usage store. Column order in `usageColumns` is relied upon by the row readers.
enum UsageStoreSQL {
    static let inMemoryPath = ":memory:"
    static let busyTimeoutMilliseconds: Int32 = 5_000

    static let enableWAL = "PRAGMA journal_mode=WAL"

    /// Read-only opens (`UsageStore(readOnlyDatabaseURL:)`): `mode=ro` with the `-shm` mapped read-only (no byte written, not even a read mark) first, then `immutable=1` for a WAL database
    /// left without its `-shm`. An extended result code keeps its primary code in the low byte.
    static let readOnlyQuery = "?mode=ro&readonly_shm=1"
    static let immutableQuery = "?immutable=1"
    static let primaryResultCodeMask: Int32 = 0xFF
    static let openProbe = "SELECT count(*) FROM sqlite_master"

    static let createSchema = """
    CREATE TABLE IF NOT EXISTS usage(
        id TEXT PRIMARY KEY, provider TEXT NOT NULL, session_id TEXT NOT NULL, project TEXT NOT NULL,
        ts REAL NOT NULL, input INT NOT NULL, cache_creation INT NOT NULL, cache_read INT NOT NULL,
        output INT NOT NULL, reasoning INT NOT NULL
    );
    CREATE INDEX IF NOT EXISTS usage_ts ON usage(ts);
    CREATE TABLE IF NOT EXISTS file_offsets(
        path TEXT PRIMARY KEY, offset INT NOT NULL, identity TEXT NOT NULL DEFAULT '', modified_ns INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE IF NOT EXISTS limits(provider TEXT PRIMARY KEY, json TEXT NOT NULL, observed_at REAL NOT NULL);
    CREATE TABLE IF NOT EXISTS limit_readings(
        provider TEXT NOT NULL, source TEXT NOT NULL, json TEXT NOT NULL, observed_at REAL NOT NULL,
        PRIMARY KEY(provider, source)
    );
    CREATE TABLE IF NOT EXISTS quota_samples(
        provider TEXT NOT NULL, window_kind TEXT NOT NULL, used_percent REAL NOT NULL, observed_at REAL NOT NULL
    );
    CREATE INDEX IF NOT EXISTS quota_samples_at ON quota_samples(observed_at);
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
    static let selectSessionsSince = """
    SELECT provider, session_id, input, cache_creation, cache_read, output, reasoning
    FROM usage WHERE ts >= ? AND ts < ?
    """
    static let selectProviderSince = """
    SELECT provider, project, ts, input, cache_creation, cache_read, output, reasoning
    FROM usage WHERE provider = ? AND ts >= ?
    """

    static let offsetColumns = "PRAGMA table_info(file_offsets)"
    static let addOffsetIdentity = "ALTER TABLE file_offsets ADD COLUMN identity TEXT NOT NULL DEFAULT ''"
    static let addOffsetModified = "ALTER TABLE file_offsets ADD COLUMN modified_ns INTEGER NOT NULL DEFAULT 0"
    static let selectCursors = "SELECT path, offset, identity, modified_ns FROM file_offsets"
    static let selectOffset = "SELECT offset FROM file_offsets WHERE path = ?"
    static let selectAllOffsets = "SELECT path, offset FROM file_offsets"
    static let upsertOffset = """
    INSERT INTO file_offsets(path, offset, identity, modified_ns) VALUES(?, ?, ?, ?)
    ON CONFLICT(path) DO UPDATE SET offset = excluded.offset, identity = excluded.identity, modified_ns = excluded.modified_ns
    """

    /// One row per (provider, source). An older observation never overwrites a newer one of the same source.
    static let upsertReading = """
    INSERT INTO limit_readings(provider, source, json, observed_at) VALUES(?, ?, ?, ?)
    ON CONFLICT(provider, source) DO UPDATE SET json = excluded.json, observed_at = excluded.observed_at
    WHERE excluded.observed_at >= limit_readings.observed_at
    """
    static let selectReadings = "SELECT json FROM limit_readings WHERE provider = ? ORDER BY observed_at DESC"

    /// The table of the single merged row per provider, from before sources existed. Read-only now; never dropped.
    static let selectLegacyLimits = "SELECT json FROM limits WHERE provider = ?"

    /// Only provider, window, percentage and time: nothing about the work being done.
    static let insertQuotaSample = """
    INSERT INTO quota_samples(provider, window_kind, used_percent, observed_at) VALUES(?, ?, ?, ?)
    """
    static let pruneQuotaSamples = "DELETE FROM quota_samples WHERE observed_at < ?"
    static let selectQuotaSamples = """
    SELECT provider, window_kind, used_percent, observed_at FROM quota_samples WHERE observed_at >= ? ORDER BY observed_at
    """
}
