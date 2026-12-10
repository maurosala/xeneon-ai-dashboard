import Foundation
import SQLite3

/// Antigravity's `conversation_summaries.db` (undocumented, observed on Antigravity 2.39): location, the only columns
/// read and how it is opened. Never `preview`, `raw_summary` or the FTS table: they hold prompt text.
enum AntigravitySummariesKeys {
    /// Relative to the home directory.
    static let databasePath = ".gemini/antigravity/conversation_summaries.db"
    /// Test-only override, read by `SourcePaths.resolved(environment:)`.
    static let databaseEnvironmentKey = "XENEON_AI_DASHBOARD_ANTIGRAVITY_SUMMARIES"

    /// Read-only URI query first. `readonly_shm=1` maps the `-shm` wal-index read-only: `mode=ro` alone still writes
    /// its read mark there (byte-compared, SQLite 3.54), this writes no byte of any file and still reads the titles
    /// only in the `-wal` (I2). A DB in WAL mode without `-shm` cannot be opened that way (SQLITE_CANTOPEN), so it is
    /// read again as immutable, which creates nothing (titles only in a `-wal` then show after Antigravity checkpoints).
    static let readOnlyQuery = "?mode=ro&readonly_shm=1"
    static let immutableQuery = "?immutable=1"
    static let cantOpenCode = SQLITE_CANTOPEN
    /// An extended result code keeps its primary code (such as `cantOpenCode`) in the low byte.
    static let primaryResultCodeMask: Int32 = 0xFF
    /// Short: the read runs inside the engine, and a busy DB is simply read again at the next refresh.
    static let busyTimeoutMilliseconds: Int32 = 200

    /// Column order of `selectSummaries`' rows.
    static let idColumn: Int32 = 0
    static let titleColumn: Int32 = 1
    static let nestingDepthColumn: Int32 = 2
    static let parentColumn: Int32 = 3

    /// Followed by one `?` per id, comma separated, and `)`.
    static let selectSummariesPrefix = """
        SELECT conversation_id, title, nesting_depth, parent_conversation_id FROM conversation_summaries \
        WHERE conversation_id IN (
        """
    static let selectSummariesSuffix = ")"
    static let parameter = "?"
    static let parameterSeparator = ","
}
