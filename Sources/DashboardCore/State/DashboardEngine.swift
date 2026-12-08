import Foundation

/// Owns ingestion, the session state machine and the state builder, serialized by the actor.
///
/// - `refresh(now:)`: one incremental ingestion pass (slow on the very first run: the whole history), then a rebuild.
/// - `rebuild(now:)`: recomputes the state from what is already known — session expiry, limits, statistics —
///   without reading the sources. Cheap: meant for the clock tick.
/// - Ingestion errors never throw: they end up, summarized, in `DashboardState.ingestionError` and stay there
///   (also in rebuilt states) until a refresh succeeds. Only a failing archive query throws.
/// - Session state persistence: offsets are stored, so events already read are never read again. The state machine
///   is therefore saved to `paths.sessionState` after every refresh that applied events, and reloaded at init —
///   otherwise a session waiting for permission at restart would never reappear (it emits nothing until answered).
///   A missing file is a first run; an unreadable one gives an empty machine (logged). Expiry still applies at read.
public actor DashboardEngine {
    private let ingestion: IngestionService
    private let builder: DashboardStateBuilder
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
        ingestion = IngestionService(paths: paths, store: store)
        builder = DashboardStateBuilder(store: store, calendar: calendar)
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

    public func refresh(now: Date) throws -> DashboardState {
        ingest(now: now)
        return try rebuild(now: now)
    }

    public func rebuild(now: Date) throws -> DashboardState {
        try builder.build(sessions: sessions.snapshots(at: now), now: now).withIngestionError(ingestionError)
    }

    private func ingest(now: Date) {
        do {
            let events = SessionEventFilter.recent(try ingestion.ingestAll(), now: now)
            for event in events { sessions.apply(event) }
            if !events.isEmpty { saveSessions() }
            ingestionError = Self.summary(of: ingestion.lastErrors)
        } catch IngestionError.nothingReadable(let errors) {
            ingestionError = Self.summary(of: errors)
        } catch {
            ingestionError = ErrorText.short(error)
        }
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
