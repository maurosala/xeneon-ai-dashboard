import Foundation

/// Owns ingestion, the session state machine and the state builder, serialized by the actor.
///
/// - `refresh(now:)`: one incremental ingestion pass (slow on the very first run: the whole history), then a rebuild.
/// - `rebuild(now:)`: recomputes the state from what is already known — session expiry, limits, statistics —
///   without reading the sources. Cheap: meant for the clock tick.
/// - Ingestion errors never throw: they end up, summarized, in `DashboardState.ingestionError` and stay there
///   (also in rebuilt states) until a refresh succeeds. Only a failing archive query throws.
public actor DashboardEngine {
    private let ingestion: IngestionService
    private let builder: DashboardStateBuilder
    private var sessions = SessionStateMachine()
    private var ingestionError: String?

    public init(paths: SourcePaths, store: UsageStore, calendar: Calendar = .current) {
        ingestion = IngestionService(paths: paths, store: store)
        builder = DashboardStateBuilder(store: store, calendar: calendar)
    }

    /// Opens (creating it if needed) the archive in `paths.dataDir`.
    public static func open(paths: SourcePaths, calendar: Calendar = .current) throws -> DashboardEngine {
        DashboardEngine(paths: paths, store: try UsageStore(databaseURL: paths.database), calendar: calendar)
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
            let events = try ingestion.ingestAll()
            for event in SessionEventFilter.recent(events, now: now) { sessions.apply(event) }
            ingestionError = Self.summary(of: ingestion.lastErrors)
        } catch IngestionError.nothingReadable(let errors) {
            ingestionError = Self.summary(of: errors)
        } catch {
            ingestionError = ErrorText.short(error)
        }
    }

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
