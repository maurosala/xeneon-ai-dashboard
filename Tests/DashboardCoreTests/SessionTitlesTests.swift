import Foundation
import SQLite3
import Testing
@testable import DashboardCore

private let t0 = Date(timeIntervalSince1970: 1_796_895_000)

private func session(_ provider: Provider, _ id: String, _ state: SessionState = .working(since: t0), name: String? = nil) -> SessionSnapshot {
    SessionSnapshot(provider: provider, sessionId: id, project: "", state: state, lastAction: nil, name: name)
}

// MARK: Pure rules

/// L2, L3: names fill the sessions that have none, a `claude agents` name stays; hidden sessions leave the list, so they
/// count nowhere (counts come from the sessions).
@Test func titlesNameUnnamedSessionsAndHideSubagents() {
    let sessions = [
        session(.codex, "c1"),
        session(.claude, "k1", name: "from agents"),
        session(.antigravity, "a1", .waiting(.question, since: t0)),
        session(.antigravity, "sub", .waiting(.question, since: t0)),
        session(.antigravity, "sub2", .working(since: t0)),
    ]
    let titles = SessionTitles(
        names: ["codex:c1": "Elenca i file in Downloads", "claude:k1": "ignored", "antigravity:a1": "Ricerca"],
        hidden: ["antigravity:sub", "antigravity:sub2"]
    )
    let titled = SessionTitling.apply(titles, to: sessions)
    #expect(titled.map(\.id) == ["codex:c1", "claude:k1", "antigravity:a1"])
    #expect(titled.map(\.title) == ["Elenca i file in Downloads", "from agents", "Ricerca"])

    let state = DashboardStateBuilder.build(sessions: sessions, figures: .none, now: t0, titles: titles)
    #expect(state.sessions.count == 3)
    #expect(state.waitingCount == 1)
    #expect(state.workingCount == 2)
    #expect(state.sessions.allSatisfy { !titles.hidden.contains($0.id) })
}

@Test func untitledSessionIdsArePerProvider() {
    let sessions = [session(.codex, "c1"), session(.codex, "c2", name: "named"), session(.antigravity, "a1"), session(.codex, "c3", name: " ")]
    #expect(SessionTitling.untitledSessionIds(of: .codex, in: sessions) == ["c1", "c3"])
    #expect(SessionTitling.untitledSessionIds(of: .antigravity, in: sessions) == ["a1"])
    #expect(SessionTitling.untitledSessionIds(of: .claude, in: sessions).isEmpty)
    #expect(SessionTitling.sessionIds(of: .codex, in: sessions) == ["c1", "c2", "c3"])
    #expect(SessionTitling.sessionIds(of: .claude, in: sessions).isEmpty)
}

/// L2: only Antigravity ids the dashboard has seen are looked up, and again only while their title is still empty and
/// they are not known subagents.
@Test func antigravityLookupSkipsKnownTitlesAndSubagents() {
    let sessions = [session(.antigravity, "new"), session(.antigravity, "titled"), session(.antigravity, "empty"),
                    session(.antigravity, "sub"), session(.codex, "c1")]
    let known: [String: AntigravityConversationSummary] = [
        "titled": AntigravityConversationSummary(title: "Ricerca", isSubagent: false),
        "empty": AntigravityConversationSummary(title: "", isSubagent: false),
        "sub": AntigravityConversationSummary(title: "", isSubagent: true),
    ]
    #expect(SessionTitling.antigravityLookupIds(sessions: sessions, known: known) == ["empty", "new"])
    let titles = SessionTitling.titles(codexNames: ["c1": "Codex"], antigravity: known)
    #expect(titles.names == ["codex:c1": "Codex", "antigravity:titled": "Ricerca"])
    #expect(titles.hidden == ["antigravity:sub"])
}

// MARK: Antigravity summaries DB

/// How the temporary DB sits on disk: a rollback journal; WAL with its `-wal` and `-shm` (Antigravity running: read
/// with `mode=ro&readonly_shm=1`); WAL without them (read-only cannot create `-shm`: SQLITE_CANTOPEN, read with `immutable=1`).
enum SummariesLayout: CaseIterable, Sendable {
    case rollback, walWithIndex, walWithoutIndex
}

/// A temporary copy of the summaries schema (every column of Antigravity 2.39's `conversation_summaries`), with
/// "SECRET" in the columns the dashboard must never read.
private struct SummariesDB {
    let dir: URL
    var url: URL { dir.appendingPathComponent("conversation_summaries.db") }

    init(layout: SummariesLayout, rows: [(id: String, title: String, depth: Int, parent: String)]) throws {
        let walMode = layout != .rollback
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("summaries-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var sql = walMode ? "PRAGMA journal_mode=WAL;" : ""
        sql += """
        CREATE TABLE conversation_summaries (conversation_id TEXT PRIMARY KEY, title TEXT NOT NULL DEFAULT '',
          preview TEXT NOT NULL DEFAULT '', step_count INTEGER NOT NULL DEFAULT 0, agent_name TEXT NOT NULL DEFAULT '',
          parent_conversation_id TEXT NOT NULL DEFAULT '', nesting_depth INTEGER NOT NULL DEFAULT 0, raw_summary BLOB);
        CREATE VIRTUAL TABLE conversation_summaries_fts USING fts5(title, preview);
        """
        for row in rows {
            sql += "INSERT INTO conversation_summaries VALUES ('\(row.id)', '\(row.title)', 'SECRET preview', 3, 'research', '\(row.parent)', \(row.depth), x'534543524554');"
        }
        try Self.run(sql, at: url)
        if layout == .walWithIndex {
            // Apple's SQLite keeps `-wal` and `-shm` after a clean close; make sure both are there.
            try Self.run("SELECT 1;", at: url)
            #expect(Set(files.keys) == ["conversation_summaries.db", "conversation_summaries.db-wal", "conversation_summaries.db-shm"])
        }
        if layout == .walWithoutIndex {
            for suffix in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
            #expect(Set(files.keys) == ["conversation_summaries.db"])
        }
    }

    /// Runs `sql` on a read-write connection and closes it (a clean close removes `-wal` and `-shm`).
    static func run(_ sql: String, at url: URL) throws {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else {
            throw UsageStoreError(message: String(cString: sqlite3_errmsg(handle)), code: sqlite3_errcode(handle))
        }
    }

    var files: [String: Data] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return Dictionary(uniqueKeysWithValues: names.map { ($0, (try? Data(contentsOf: dir.appendingPathComponent($0))) ?? Data()) })
    }

    func cleanUp() { try? FileManager.default.removeItem(at: dir) }
}

private let parent = "00000000-0000-4000-8000-000000000058"
private let rows: [(id: String, title: String, depth: Int, parent: String)] = [
    (parent, "Ricerca sui file", 0, ""),
    ("00000000-0000-4000-8000-000000000138", "", 1, parent),
    ("00000000-0000-4000-8000-000000000150", "Sotto", 0, parent),
    ("00000000-0000-4000-8000-000000000001", "", 0, ""),
]

/// L2, L3: titles and subagents by conversation id, only for the ids asked. No file is created or removed and no byte
/// of the database, its `-wal` or its `-shm` changes (I2). A DB in WAL mode without `-shm` fails
/// `mode=ro&readonly_shm=1` (SQLITE_CANTOPEN) and is read with `immutable=1`, which creates nothing.
@Test(arguments: SummariesLayout.allCases) func summariesReaderReadsTitlesAndSubagentsReadOnly(layout: SummariesLayout) throws {
    let db = try SummariesDB(layout: layout, rows: rows)
    defer { db.cleanUp() }
    let before = db.files
    let reader = AntigravitySummaryReader(url: db.url)
    let ids = rows.map(\.id) + ["00000000-0000-4000-8000-00000000ffff"]
    let summaries = reader.summaries(for: ids)
    #expect(summaries == [
        rows[0].id: AntigravityConversationSummary(title: "Ricerca sui file", isSubagent: false),
        rows[1].id: AntigravityConversationSummary(title: "", isSubagent: true),
        rows[2].id: AntigravityConversationSummary(title: "Sotto", isSubagent: true),
        rows[3].id: AntigravityConversationSummary(title: "", isSubagent: false),
    ])
    #expect(reader.summaries(for: [rows[0].id]).count == 1)
    #expect(reader.summaries(for: []).isEmpty)
    // Never written, never a file created beside it.
    let after = db.files
    #expect(Set(after.keys) == Set(before.keys))
    #expect(after == before)
}

/// I2: Antigravity running. A writer connection holds a title only in the `-wal` (not checkpointed); the reader sees it
/// and leaves `-shm` and `-wal` byte for byte as they were. The reader opens a copy taken while the writer is open:
/// inside one process SQLite shares one wal-index mapping per file, so a reader of the writer's own file would write
/// through the writer's mapping, which never happens across processes (checked by hand with a writer process).
@Test func summariesReaderNeverWritesTheWalIndex() throws {
    let db = try SummariesDB(layout: .rollback, rows: [])
    defer { db.cleanUp() }
    let live = db.dir.appendingPathComponent("live.db")
    var writer: OpaquePointer?
    defer { sqlite3_close(writer) }
    #expect(sqlite3_open(live.path, &writer) == SQLITE_OK)
    let setup = """
        PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0;
        CREATE TABLE conversation_summaries (conversation_id TEXT PRIMARY KEY, title TEXT NOT NULL DEFAULT '',
          preview TEXT NOT NULL DEFAULT '', parent_conversation_id TEXT NOT NULL DEFAULT '',
          nesting_depth INTEGER NOT NULL DEFAULT 0);
        INSERT INTO conversation_summaries VALUES ('\(rows[0].id)', 'Nel file', 'SECRET', '', 0);
        PRAGMA wal_checkpoint(TRUNCATE);
        INSERT INTO conversation_summaries VALUES ('\(rows[3].id)', 'Solo nel WAL', 'SECRET', '', 0);
        """
    #expect(sqlite3_exec(writer, setup, nil, nil, nil) == SQLITE_OK)
    let copy = db.dir.appendingPathComponent("snapshot", isDirectory: true)
    try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
    for suffix in ["", "-wal", "-shm"] {
        try FileManager.default.copyItem(atPath: live.path + suffix, toPath: copy.path + "/conversation_summaries.db" + suffix)
    }
    let url = copy.appendingPathComponent("conversation_summaries.db")
    let files = { ["", "-wal", "-shm"].map { FileManager.default.contents(atPath: url.path + $0) } }
    let before = files()
    #expect(before.allSatisfy { $0?.isEmpty == false })

    let summaries = AntigravitySummaryReader(url: url).summaries(for: [rows[0].id, rows[3].id])
    #expect(summaries[rows[0].id]?.title == "Nel file")
    #expect(summaries[rows[3].id]?.title == "Solo nel WAL")
    #expect(files() == before)
}

/// Missing DB, another schema, a corrupt file: no summaries, no error, nothing created.
@Test func summariesReaderFallsBackQuietly() throws {
    let db = try SummariesDB(layout: .rollback, rows: rows)
    defer { db.cleanUp() }
    let missing = db.dir.appendingPathComponent("missing.db")
    #expect(AntigravitySummaryReader(url: missing).summaries(for: [rows[0].id]).isEmpty)
    #expect(!FileManager.default.fileExists(atPath: missing.path))

    try SummariesDB.run("ALTER TABLE conversation_summaries RENAME COLUMN nesting_depth TO depth;", at: db.url)
    #expect(AntigravitySummaryReader(url: db.url).summaries(for: [rows[0].id]).isEmpty)

    let corrupt = db.dir.appendingPathComponent("corrupt.db")
    try Data("not a database".utf8).write(to: corrupt)
    #expect(AntigravitySummaryReader(url: corrupt).summaries(for: [rows[0].id]).isEmpty)
}

@Test func summariesPathHasATestOverride() {
    let standard = SourcePaths.resolved(environment: [:])
    #expect(standard.antigravitySummaries?.path.hasSuffix(".gemini/antigravity/conversation_summaries.db") == true)
    let overridden = SourcePaths.resolved(environment: ["XENEON_AI_DASHBOARD_ANTIGRAVITY_SUMMARIES": "/tmp/x/s.db"])
    #expect(overridden.antigravitySummaries?.path == "/tmp/x/s.db")
    // Paths built for tests read no summaries unless they name a DB.
    let bare = SourcePaths(claudeProjects: URL(fileURLWithPath: "/a"), codexSessions: URL(fileURLWithPath: "/b"), dataDir: URL(fileURLWithPath: "/c"))
    #expect(bare.antigravitySummaries == nil)
}

// MARK: Engine

private func antigravityLine(_ event: String, _ id: String, at offset: TimeInterval, extra: String = "") -> String {
    #"{"ts":\#(t0.timeIntervalSince1970 + offset),"event":"\#(event)","provider":"antigravity","payload":{"conversationId":"\#(id)","cwd":"","workspacePaths":[]\#(extra)}}"#
}

private func codexLine(_ event: String, _ id: String, at offset: TimeInterval) -> String {
    #"{"ts":\#(t0.timeIntervalSince1970 + offset),"event":"\#(event)","provider":"codex","payload":{"session_id":"\#(id)","cwd":"/Users/example/Documents/Codex/2026-12-10/fai-x20"}}"#
}

/// L2, L3 through the engine: the Antigravity title from the DB, a subagent hidden from rows and counts, a title that
/// appears later picked up at the next refresh, Codex thread names applied, and the raw id never shown.
@Test func engineAppliesTitlesAndHidesSubagents() async throws {
    let db = try SummariesDB(layout: .rollback, rows: rows)
    defer { db.cleanUp() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("titles-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let paths = SourcePaths(
        claudeProjects: root.appendingPathComponent("claude", isDirectory: true),
        codexSessions: root.appendingPathComponent("codex", isDirectory: true),
        dataDir: root.appendingPathComponent("data", isDirectory: true),
        antigravitySummaries: db.url
    )
    try FileManager.default.createDirectory(at: paths.dataDir, withIntermediateDirectories: true)
    let lines = [
        antigravityLine("PreInvocation", rows[0].id, at: 0),
        antigravityLine("PreToolUse", rows[0].id, at: 1, extra: #","toolCall":{"id":"c","name":"ask_question"}"#),
        antigravityLine("PreInvocation", rows[1].id, at: 2),
        antigravityLine("PreToolUse", rows[1].id, at: 3, extra: #","toolCall":{"id":"c","name":"ask_question"}"#),
        antigravityLine("PreInvocation", rows[3].id, at: 4),
        antigravityLine("PreInvocation", "00000000-0000-4000-8000-0000000000aa", at: 5),
        codexLine("UserPromptSubmit", "00000000-0000-4000-8000-000000000045", at: 6),
    ]
    try Data(lines.map { $0 + "\n" }.joined().utf8).write(to: paths.hookEvents)
    let engine = DashboardEngine(paths: paths, store: try UsageStore(inMemory: ()), calendar: Calendar(identifier: .gregorian), log: { _ in })
    let now = t0.addingTimeInterval(10)

    var state = try await engine.refresh(now: now)
    #expect(Set(state.sessions.map(\.title)) == ["Ricerca sui file", "Conversation 000001", "Conversation 0000aa", "fai-x20"])
    #expect(state.sessions.count == 4)
    #expect(!state.sessions.contains { $0.sessionId == rows[1].id })
    #expect(state.waitingCount == 1)
    #expect(state.workingCount == 3)

    // The title of the conversation still untitled appears later: read again, but not before 45 s (M3).
    try SummariesDB.run("UPDATE conversation_summaries SET title = 'Nuovo titolo' WHERE conversation_id = '\(rows[3].id)';", at: db.url)
    state = try await engine.refresh(now: now.addingTimeInterval(AppConstants.antigravityTitleLookupInterval - 1))
    #expect(state.sessions.first { $0.sessionId == rows[3].id }?.title != "Nuovo titolo")
    state = try await engine.refresh(now: now.addingTimeInterval(AppConstants.antigravityTitleLookupInterval))
    #expect(state.sessions.first { $0.sessionId == rows[3].id }?.title == "Nuovo titolo")

    state = try await engine.applyCodexThreadNames(
        [CodexThreadName(threadId: "00000000-0000-4000-8000-000000000045", name: "Elenca i file in Downloads")], now: now
    )
    #expect(state.sessions.first { $0.provider == .codex }?.title == "Elenca i file in Downloads")
    // A rename made in Codex replaces the name shown.
    state = try await engine.applyCodexThreadNames([CodexThreadName(threadId: "00000000-0000-4000-8000-000000000045", name: "Proqot")], now: now)
    #expect(state.sessions.first { $0.provider == .codex }?.title == "Proqot")
    // A rename to null takes the name away again.
    state = try await engine.applyCodexThreadNames([CodexThreadName(threadId: "00000000-0000-4000-8000-000000000045", name: nil)], now: now)
    #expect(state.sessions.first { $0.provider == .codex }?.title == "fai-x20")
}

/// M3: an untitled conversation is looked up for 10 minutes from its first sight, then no more.
@Test func engineStopsLookingUpTitlesAfterTheWindow() async throws {
    let db = try SummariesDB(layout: .rollback, rows: rows)
    defer { db.cleanUp() }
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("titles-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let paths = SourcePaths(
        claudeProjects: root.appendingPathComponent("claude", isDirectory: true),
        codexSessions: root.appendingPathComponent("codex", isDirectory: true),
        dataDir: root.appendingPathComponent("data", isDirectory: true),
        antigravitySummaries: db.url
    )
    try FileManager.default.createDirectory(at: paths.dataDir, withIntermediateDirectories: true)
    let late = "00000000-0000-4000-8000-0000000000aa"
    try Data((antigravityLine("PreInvocation", late, at: 0) + "\n").utf8).write(to: paths.hookEvents)
    let engine = DashboardEngine(paths: paths, store: try UsageStore(inMemory: ()), calendar: Calendar(identifier: .gregorian), log: { _ in })
    let firstSight = t0.addingTimeInterval(10)

    _ = try await engine.refresh(now: firstSight)
    try SummariesDB.run("INSERT INTO conversation_summaries (conversation_id, title) VALUES ('\(late)', 'Troppo tardi');", at: db.url)
    let state = try await engine.refresh(now: firstSight.addingTimeInterval(AppConstants.titleLookupWindow + 1))
    #expect(state.sessions.first { $0.sessionId == late }?.title != "Troppo tardi")
}

/// The ids the Codex service already asked: bounded, the oldest forgotten first.
@Test func boundedIDSetForgetsTheOldest() {
    var asked = BoundedIDSet(limit: 3)
    for id in ["a", "b", "c", "b"] { asked.insert(id) }
    #expect(asked.contains("a") && asked.contains("b") && asked.contains("c"))
    asked.insert("d")
    #expect(!asked.contains("a"))
    #expect(asked.contains("b") && asked.contains("c") && asked.contains("d"))
    #expect(asked.count == 3)
    #expect(AppConstants.codexThreadNameAskLimit > 0)
}
