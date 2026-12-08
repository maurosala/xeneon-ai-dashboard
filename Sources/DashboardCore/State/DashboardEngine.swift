import Foundation

/// Owns ingestion, the session state machine and the archive figures, serialized by the actor.
///
/// - `refresh(now:scope:)`: one incremental ingestion pass (slow on the very first run: the whole history), then a
///   rebuild. `scope` `.changed(paths)` reads only the files FSEvents reported (plus the hook log and limits file).
/// - `rebuild(now:)`: recomputes the state from what is already known — session expiry, limits, statistics —
///   without reading the sources. Cheap: meant for the clock tick; it reads the archive only on a day rollover.
/// - Statistics and limits are cached (`ArchiveFiguresCache`) and re-read only after a pass that stored new rows
///   or limits.
/// - Ingestion errors never throw: they end up, summarized, in `DashboardState.ingestionError` and stay there
///   (also in rebuilt states) until a refresh succeeds. Only a failing archive query throws.
/// - Session state persistence: offsets are stored, so events already read are never read again. The state machine
///   is therefore saved to `paths.sessionState` after a refresh that changed it (new events or pruning), and
///   reloaded at init — otherwise a session waiting for permission at restart would never reappear (it emits
///   nothing until answered). Sessions that no longer show are pruned, so the file stays small.
///   A missing file is a first run; an unreadable one gives an empty machine (logged). Expiry still applies at read.
public actor DashboardEngine {
    private let store: UsageStore
    private let ingestion: IngestionService
    private var figures: ArchiveFiguresCache
    private let sessionStateURL: URL
    private let log: @Sendable (String) -> Void
    private var sessions: SessionStateMachine
    private var ingestionError: String?

    public init(
        paths: SourcePaths,
        store: UsageStore,
        calendar: Calendar = .current,
        log: @escaping @Sendable (String) -> Void = DashboardEngine.logToStandardError
    ) {
        self.store = store
        ingestion = IngestionService(paths: paths, store: store)
        figures = ArchiveFiguresCache(store: store, calendar: calendar)
        sessionStateURL = paths.sessionState
        self.log = log
        sessions = Self.loadSessions(from: paths.sessionState, log: log)
    }

    /// Opens (creating it if needed) the archive in `paths.dataDir`.
    public static func open(paths: SourcePaths, calendar: Calendar = .current) throws -> DashboardEngine {
        DashboardEngine(paths: paths, store: try UsageStore(databaseURL: paths.database), calendar: calendar)
    }

    public static let logToStandardError: @Sendable (String) -> Void = { message in
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    public func refresh(now: Date, scope: IngestionScope = .all) throws -> DashboardState {
        let changes = ingest(now: now, scope: scope)
        return state(figures: try figures.figures(now: now, after: changes), now: now)
    }

    public func rebuild(now: Date) throws -> DashboardState {
        state(figures: try figures.figures(now: now), now: now)
    }

    /// Stores limits that did not come from the sources (the Anthropic API), merged window by window with the
    /// stored ones, and returns the state with them shown at once.
    public func storeLimits(_ limits: ProviderLimits, now: Date) throws -> DashboardState {
        try store.saveMergingLimits(limits)
        return state(figures: try figures.figures(now: now, after: ArchiveChanges(hasNewLimits: true)), now: now)
    }

    private func state(figures: ArchiveFigures, now: Date) -> DashboardState {
        DashboardStateBuilder.build(sessions: sessions.snapshots(at: now), figures: figures, now: now)
            .withIngestionError(ingestionError)
    }

    /// - Returns: what the pass stored in the archive.
    private func ingest(now: Date, scope: IngestionScope) -> ArchiveChanges {
        let before = sessions
        do {
            let events = SessionEventFilter.recent(try ingestion.ingest(scope), now: now)
            for event in events { sessions.apply(event) }
            ingestionError = Self.summary(of: ingestion.lastErrors)
        } catch IngestionError.nothingReadable(let errors) {
            ingestionError = Self.summary(of: errors)
        } catch {
            ingestionError = ErrorText.short(error)
        }
        sessions.prune(at: now)
        if sessions != before { saveSessions() }
        return ingestion.lastChanges
    }

    // MARK: Session state file

    private static func loadSessions(from url: URL, log: (String) -> Void) -> SessionStateMachine {
        guard FileManager.default.fileExists(atPath: url.path) else { return SessionStateMachine() }
        do {
            return try JSONDecoder().decode(SessionStateMachine.self, from: Data(contentsOf: url))
        } catch {
            log("\(url.lastPathComponent): ignored, starting with no sessions: \(ErrorText.short(error))")
            return SessionStateMachine()
        }
    }

    /// Atomic (write to a temporary file, then rename): a crash never leaves a half-written file.
    private func saveSessions() {
        do {
            try FileManager.default.createDirectory(
                at: sessionStateURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try JSONEncoder().encode(sessions).write(to: sessionStateURL, options: .atomic)
        } catch {
            log("\(sessionStateURL.lastPathComponent): not saved: \(ErrorText.short(error))")
        }
    }

    // MARK: Errors

    /// The first error with its path shortened to the file name, then how many more there are: "s.jsonl: reason (+2)".
    static func summary(of errors: [String]) -> String? {
        guard let first = errors.first.map(shortenedPath) else { return nil }
        return errors.count > 1 ? "\(first) (+\(errors.count - 1))" : first
    }

    /// `IngestionService.lastErrors` entries read "/full/path: reason".
    private static func shortenedPath(_ entry: String) -> String {
        guard entry.hasPrefix("/"), let separator = entry.range(of: ": ") else { return entry }
        let fileName = URL(fileURLWithPath: String(entry[..<separator.lowerBound])).lastPathComponent
        return fileName + entry[separator.lowerBound...]
    }
}
