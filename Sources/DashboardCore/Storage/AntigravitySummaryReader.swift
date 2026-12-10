import Foundation

/// Reads titles and subagent links from Antigravity's `conversation_summaries.db` (undocumented; read-only access
/// approved): only `conversation_id`, `title`, `nesting_depth` and `parent_conversation_id`, only for the ids asked.
///
/// - Opened read-only through a URI, `mode=ro&readonly_shm=1` first (the `-shm` wal-index mapped read-only, so not
///   even a read mark is written there); when that fails with SQLITE_CANTOPEN (a DB in WAL mode without `-shm`: a
///   read-only connection cannot create it), again with `immutable=1`. Never writes a byte, never creates a file.
/// - A missing DB, another schema or any other error reads as no summaries: the titles fall back, nothing is shown
///   and nothing about the contents is logged.
struct AntigravitySummaryReader: Sendable {
    private typealias Keys = AntigravitySummariesKeys

    let url: URL

    func summaries(for ids: [String]) -> [String: AntigravityConversationSummary] {
        guard !ids.isEmpty, FileManager.default.fileExists(atPath: url.path) else { return [:] }
        do {
            return try read(ids, query: Keys.readOnlyQuery)
        } catch let error as UsageStoreError where error.code & Keys.primaryResultCodeMask == Keys.cantOpenCode {
            return (try? read(ids, query: Keys.immutableQuery)) ?? [:]
        } catch {
            return [:]
        }
    }

    private func read(_ ids: [String], query: String) throws -> [String: AntigravityConversationSummary] {
        let connection = try SQLiteConnection(
            readOnlyURI: url.absoluteString + query, busyTimeout: Keys.busyTimeoutMilliseconds
        )
        let placeholders = Array(repeating: Keys.parameter, count: ids.count).joined(separator: Keys.parameterSeparator)
        let rows = try connection.query(
            Keys.selectSummariesPrefix + placeholders + Keys.selectSummariesSuffix, ids.map(SQLValue.text)
        ) { row in
            (id: row.text(Keys.idColumn), summary: AntigravityConversationSummary(
                title: row.text(Keys.titleColumn),
                isSubagent: row.int(Keys.nestingDepthColumn) > 0 || !row.text(Keys.parentColumn).isEmpty
            ))
        }
        return Dictionary(rows.map { ($0.id, $0.summary) }, uniquingKeysWith: { first, _ in first })
    }
}
