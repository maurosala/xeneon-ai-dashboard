import Foundation

/// Owns ingestion, the session state machine and the archive figures, serialized by the actor.
///
/// - `ingest(now:scope:)`: one incremental ingestion pass (slow on the very first run: the whole history). It runs
///   on `IngestionWorker`, so the actor is free meanwhile: `claude agents` reads, limits and rebuilds are served at
///   once instead of waiting behind the first import. `scope` `.changed(paths)` reads only the files FSEvents
///   reported (plus the hook log and limits file).
/// - `rebuild(now:)`: recomputes the state from what is already known — session expiry, limits, statistics —
///   without reading the sources. Cheap: meant for the clock tick; it reads the archive only on a day rollover.
/// - Statistics and limits are cached (`ArchiveFiguresCache`) and re-read only after a pass that stored new rows
///   or limits, by the first state computed after it. While a pass runs, states use the figures already cached, so a
///   half-imported archive is never shown or cached. The first pass reads them right before it starts: on a restart
///   the archive is whole and its figures show at once; on a first launch it is empty and cheap to read.
/// - Ingestion errors never throw: they end up, summarized, in `DashboardState.ingestionError` and stay there
///   (also in rebuilt states) until a refresh succeeds. Only a failing archive query throws.
/// - Session state persistence: offsets are stored, so events already read are never read again. The state machine
///   is therefore saved to `paths.sessionState` after a refresh that changed it (new events or pruning), and
///   reloaded at init — otherwise a session waiting for permission at restart would never reappear (it emits
///   nothing until answered). Sessions that no longer show are pruned, so the file stays small.
///   A missing file is a first run; an unreadable one gives an empty machine (logged). Expiry still applies at read.
/// - `claude agents`: `applyClaudeAgents(_:now:)` folds each poll into the agents view (`ClaudeAgentsReconciler`),
///   which is merged with the hook sessions at every state (`ClaudeSessionMerger`). The view is saved apart, to
///   `paths.claudeAgentsState` (`ClaudeAgentsRecord`), whenever its sessions change; `sessions.json` keeps its format,
///   so old files load as before and a missing agents file is an empty view.
/// - Session titles (`SessionTitles`): Codex thread names arrive through `applyCodexThreadNames(_:now:)`; Antigravity
///   titles and subagent links are read from the summaries DB (`AntigravitySummaryReader`) after each pass, only for
///   the conversations seen and still untitled, each at most every `antigravityTitleLookupInterval` and for
///   `titleLookupWindow` after its first sight (`TitleLookupLedger`, M3). Both are kept in memory for the sessions
///   the state machine still holds, so they stay bounded; subagent conversations are hidden from the state (never
///   from collection).
/// - Request texts: `applyRequestText(_:now:)` keeps each text in memory (`PendingRequestStore`), fed too by every
///   ingested event; they are shown in `DashboardState.requests` and never saved anywhere.
/// - Activity Stream (`ActivityLog`, memory only, never saved): each ingested event logs its session's change (source
///   hooks); sessions only `claude agents` knows log the state changes seen between two states (source claude
///   agents). The first pass also runs, off the actor and beside the pass, a one-time replay of the hook log's tail
///   (`ActivityReplay`), whose events seed the log; duplicates are skipped.
/// - Integration statuses: `IntegrationStatus.defaults`, overridden by the last read outcome of `claude agents`, by
///   the last Codex app-server read (`applyCodexQuota(_:now:)`) and by `setIntegrationStatus(_:for:)`.
public actor DashboardEngine {
    private let store: UsageStore
    private let ingestion: IngestionWorker
    private var figures: ArchiveFiguresCache
    private let sessionStateURL: URL
    private let claudeAgentsURL: URL
    private let log: @Sendable (String) -> Void
    private var sessions: SessionStateMachine
    private var claudeAgents: ClaudeAgentsRecord
    /// Request texts (`RequestTextListener`'s socket texts): memory only, never saved, so a restart forgets them.
    private var requests = PendingRequestStore()
    /// The Activity Stream: memory only, never saved.
    private var activity = ActivityLog()
    /// The sessions only `claude agents` knew at the last state, to find their state changes.
    private var lastAgentsOnly: [SessionSnapshot.ID: SessionSnapshot] = [:]
    /// The sessions both `claude agents` and the hooks knew at the last state, to find their process going away.
    private var lastHookKnownAgents: [SessionSnapshot.ID: SessionSnapshot] = [:]
    private let hookLogURL: URL
    private let rotatedHookLogURL: URL
    private var hasStartedActivityReplay = false
    public private(set) var latestHookEvents: [Provider: Date] = [:]
    /// In memory only: a successful read that changed nothing is not saved.
    private var claudeAgentsReceivedAt: Date?
    private var reportedIntegrations: [Provider: IntegrationStatus] = [:]
    private let summaryReader: AntigravitySummaryReader?
    /// By conversation id, for the Antigravity sessions the state machine holds.
    private var antigravitySummaries: [String: AntigravityConversationSummary] = [:]
    /// Which untitled conversations to read from the summaries DB now.
    private var antigravityTitleLookups = TitleLookupLedger(policy: .antigravityTitles)
    /// By thread id (the hook `session_id`), for the Codex sessions the state machine holds.
    private var codexThreadNames: [String: String] = [:]
    /// The last 24 h of quota samples, loaded from the store by the first state.
    private var quotaSamples = QuotaSampleBook()
    private var hasLoadedQuotaSamples = false
    private var ingestionError: String?
    private var disabledSources: Set<QuotaSource> = []
    private var passesInFlight = 0
    /// What the passes (and stored limits) changed since the figures were last read; nil when nothing did.
    private var pendingChanges: ArchiveChanges?

    public init(
        paths: SourcePaths,
        store: UsageStore,
        calendar: Calendar = .current,
        log: @escaping @Sendable (String) -> Void = DashboardEngine.logToStandardError
    ) {
        self.init(paths: paths, store: store, calendar: calendar, log: log, willRunPass: nil)
    }

    /// `willRunPass`: test seam, called on the ingestion queue right before each pass.
    init(
        paths: SourcePaths, store: UsageStore, calendar: Calendar, log: @escaping @Sendable (String) -> Void,
        willRunPass: (@Sendable () -> Void)?
    ) {
        self.store = store
        ingestion = IngestionWorker(service: IngestionService(paths: paths, store: store), willRunPass: willRunPass)
        figures = ArchiveFiguresCache(store: store, calendar: calendar)
        sessionStateURL = paths.sessionState
        claudeAgentsURL = paths.claudeAgentsState
        hookLogURL = paths.hookEvents
        rotatedHookLogURL = paths.rotatedHookEvents
        self.log = log
        sessions = JSONStateFile.load(SessionStateMachine.self, from: paths.sessionState, log: log) ?? SessionStateMachine()
        claudeAgents = Self.loadClaudeAgents(from: paths.claudeAgentsState, log: log)
        claudeAgentsReceivedAt = claudeAgents.lastReceivedAt
        summaryReader = paths.antigravitySummaries.map(AntigravitySummaryReader.init(url:))
    }

    /// Opens (creating it if needed) the archive in `paths.dataDir`.
    public static func open(paths: SourcePaths, calendar: Calendar = .current) throws -> DashboardEngine {
        DashboardEngine(paths: paths, store: try UsageStore(databaseURL: paths.database), calendar: calendar)
    }

    public static let logToStandardError: @Sendable (String) -> Void = { message in
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    public func rebuild(now: Date) throws -> DashboardState {
        state(figures: try currentFigures(now: now), now: now)
    }

    /// Stores a reading that did not come from the sources (the Anthropic API poller's, source `anthropicAPI`) beside
    /// the other sources' readings, and returns the state with it shown at once (once the running pass ends, if any).
    public func storeLimits(_ limits: ProviderLimits, now: Date) throws -> DashboardState {
        try store.saveReading(limits)
        record(ArchiveChanges(hasNewLimits: true))
        return try rebuild(now: now)
    }

    /// Folds one `claude agents` read into the agents view: a valid list reconciles it, a failure keeps it as stale.
    public func applyClaudeAgents(_ result: Result<[ClaudeAgentEntry], Error>, now: Date) throws -> DashboardState {
        try applyClaudeAgents(.read(result), now: now)
    }

    /// Folds one poll into the agents view: only a valid list reconciles it; a failed read or a missing binary keeps
    /// it, marked stale, until `deadSessionRetention` after the last valid read. Either way expired entries leave the
    /// saved file too. The Claude integration status reports the outcome (`ClaudeAgentsPollOutcome.integrationStatus`).
    public func applyClaudeAgents(_ outcome: ClaudeAgentsPollOutcome, now: Date) throws -> DashboardState {
        var next = claudeAgents
        if case .read(.success(let entries)) = outcome {
            next.sessions = ClaudeAgentsReconciler.reconcile(previous: claudeAgents.sessions, entries: entries, now: now)
            claudeAgentsReceivedAt = now
        } else {
            next.sessions = ClaudeAgentsReconciler.markStale(
                previous: claudeAgents.sessions, lastReceivedAt: claudeAgentsReceivedAt ?? now, now: now
            )
        }
        reportedIntegrations[.claude] = outcome.integrationStatus
        if next.sessions != claudeAgents.sessions {
            next.lastReceivedAt = claudeAgentsReceivedAt
            claudeAgents = next
            JSONStateFile.save(claudeAgents, to: claudeAgentsURL, log: log)
        }
        return try rebuild(now: now)
    }

    /// Folds one Codex app-server read: a reading is stored like any other (`storeLimits`); every outcome sets the
    /// Codex integration status (`CodexQuotaOutcome.integrationStatus`). A failure stores nothing, so the last
    /// reading stays and ages under the stale rules.
    public func applyCodexQuota(_ outcome: CodexQuotaOutcome, now: Date) throws -> DashboardState {
        reportedIntegrations[.codex] = outcome.integrationStatus
        if case .limits(let limits) = outcome { return try storeLimits(limits, now: now) }
        return try rebuild(now: now)
    }

    /// Folds one `agy usage --json` read, as `applyCodexQuota` does: a reading is stored (`storeLimits`), every outcome
    /// sets the Antigravity integration status, and anything else stores nothing, so the last reading ages.
    public func applyAntigravityQuota(_ outcome: AntigravityQuotaOutcome, now: Date) throws -> DashboardState {
        reportedIntegrations[.antigravity] = outcome.integrationStatus
        if case .limits(let limits) = outcome { return try storeLimits(limits, now: now) }
        return try rebuild(now: now)
    }

    /// Folds Codex thread names (`CodexQuotaService`): a name shows as the session's title, `nil` (or a blank one)
    /// takes it away.
    public func applyCodexThreadNames(_ names: [CodexThreadName], now: Date) throws -> DashboardState {
        for thread in names {
            let name = thread.name?.trimmingCharacters(in: .whitespaces) ?? ""
            codexThreadNames[thread.threadId] = name.isEmpty ? nil : name
        }
        return try rebuild(now: now)
    }

    /// Folds one request text received over the relay's socket: shown while its session waits (or failed), gone when
    /// the session moves on. Saves nothing: request text never reaches a file.
    public func applyRequestText(_ text: RequestText, now: Date) throws -> DashboardState {
        requests.insert(text)
        requests.prune(at: now)
        return try rebuild(now: now)
    }

    /// Reports a status found outside the engine (e.g. `notInstalled` when no `claude` binary is found).
    /// Shown from the next state on.
    public func setIntegrationStatus(_ status: IntegrationStatus, for provider: Provider) {
        reportedIntegrations[provider] = status
    }

    /// Ruling R2: whether the Anthropic API reading takes precedence in `QuotaSelection` (the app's Anthropic toggle).
    /// Defaults to enabled; shown from the next state on.
    public func setAnthropicAPIEnabled(_ enabled: Bool) {
        if enabled { disabledSources.remove(.anthropicAPI) } else { disabledSources.insert(.anthropicAPI) }
    }

    private func state(figures: ArchiveFigures, now: Date) -> DashboardState {
        let hookSessions = sessions.snapshots(at: now)
        let merged = ClaudeSessionMerger.merge(
            hook: hookSessions, activity: sessions.activity, agents: Array(claudeAgents.sessions.values), now: now
        )
        recordClaudeAgentsChanges(merged: merged, hook: hookSessions)
        let withData = Self.providersWithData(figures: figures, sessions: hookSessions)
        let integrations = IntegrationStatus.defaults(providersWithData: withData)
            .merging(reportedIntegrations) { _, reported in reported }
        let titles = SessionTitling.titles(codexNames: codexThreadNames, antigravity: antigravitySummaries)
        let built = DashboardStateBuilder.build(sessions: merged, figures: figures, now: now, integrations: integrations,
                                                disabledSources: disabledSources, titles: titles)
        return built
            .withBurn(recordQuotaSamples(from: built.limits, now: now))
            .withIngestionError(ingestionError)
            .withRequests(requests.shown(for: merged))
            .withActivity(activity.events)
    }

    /// Keeps and stores the samples of the official readings in `limits`, and returns the burn of the last 24 h.
    /// A store error is logged (fixed line, no data) and never stops the state.
    private func recordQuotaSamples(
        from limits: [Provider: ProviderLimitDisplay], now: Date
    ) -> [Provider: [LimitWindowKind: QuotaBurn]] {
        let cutoff = now.addingTimeInterval(-AppConstants.quotaSampleRetention)
        if !hasLoadedQuotaSamples {
            hasLoadedQuotaSamples = true
            do { quotaSamples.load(try store.quotaSamples(since: cutoff)) } catch { log(EngineLogCopy.quotaSamplesReadFailed) }
        }
        quotaSamples.prune(before: cutoff)
        for sample in quotaSamples.record(limits) {
            do { try store.insertQuotaSample(sample, pruningBefore: cutoff) } catch { log(EngineLogCopy.quotaSamplesWriteFailed) }
        }
        return quotaSamples.burn(now: now)
    }

    /// What `claude agents` alone can tell, logged between the last state and this one (source claude agents):
    /// - the sessions only `claude agents` knows (no hook snapshot) have no events: a state change is logged at the new
    ///   state's `since`, their process going away (`noProcess`) as `ended` at that time. A first sight logs nothing
    ///   (no history, design §3);
    /// - the sessions the hooks know are logged from their events, so a poll that sees a change before the hook log
    ///   does cannot log it twice, at two times or (a question reported as a permission prompt) as two kinds. Only
    ///   their process going away (`noProcess`) is logged, as `ended` at that time.
    /// Nothing is logged for a session whose newest event is already `ended`.
    private func recordClaudeAgentsChanges(merged: [SessionSnapshot], hook: [SessionSnapshot]) {
        let hookIds = Set(hook.map(\.id))
        let listedIds = Set(claudeAgents.sessions.values.map(\.id))
        var agentsOnly: [SessionSnapshot.ID: SessionSnapshot] = [:]
        var hookKnown: [SessionSnapshot.ID: SessionSnapshot] = [:]
        for session in merged where listedIds.contains(session.id) {
            let isHookKnown = hookIds.contains(session.id)
            if isHookKnown { hookKnown[session.id] = session } else { agentsOnly[session.id] = session }
            guard !activity.hasEnded(session.id),
                  let previous = isHookKnown ? lastHookKnownAgents[session.id] : lastAgentsOnly[session.id]
            else { continue }
            if !previous.hasEndedProcess, case .noProcess(let since) = session.liveness {
                activity.recordStateChange(before: previous, after: nil, at: since, source: .claudeAgents)
            } else if !isHookKnown, previous.state != session.state {
                activity.recordStateChange(before: previous, after: session, at: session.state.since, source: .claudeAgents)
            }
        }
        lastAgentsOnly = agentsOnly
        lastHookKnownAgents = hookKnown
    }

    /// The providers with any limit, token or session known.
    private static func providersWithData(figures: ArchiveFigures, sessions: [SessionSnapshot]) -> Set<Provider> {
        Set(Provider.allCases.filter { provider in
            figures.limits[provider]?.isEmpty == false
                || figures.daily.contains { ($0.byProvider[provider] ?? 0) > 0 }
                || sessions.contains { $0.provider == provider }
        })
    }

    /// One ingestion pass: its events go to the session state machine, what it stored to the next figures read.
    /// The actor is free while the pass runs.
    /// - Returns: whether a recent event ended a Claude turn (the Anthropic limits are worth asking again).
    @discardableResult
    public func ingest(now: Date, scope: IngestionScope = .all) async -> Bool {
        readFiguresBeforeFirstPass(now: now)
        let replay = startActivityReplay(now: now)
        passesInFlight += 1
        let pass = await ingestion.run(scope)
        passesInFlight -= 1
        latestHookEvents.merge(pass.latestHookEvents, uniquingKeysWith: max)
        let before = sessions
        var endedClaudeTurn = false
        do {
            let events = SessionEventFilter.recent(try pass.events.get(), now: now)
            for event in events { apply(event) }
            endedClaudeTurn = events.contains { $0.endsAClaudeTurn }
            ingestionError = Self.summary(of: pass.errors)
        } catch IngestionError.nothingReadable(let errors) {
            ingestionError = Self.summary(of: errors)
        } catch {
            ingestionError = ErrorText.short(error)
        }
        sessions.prune(at: now)
        requests.prune(at: now)
        if sessions != before { JSONStateFile.save(sessions, to: sessionStateURL, log: log) }
        record(pass.changes)
        refreshTitles(now: now)
        if let replay { seedActivity(with: await replay.value) }
        return endedClaudeTurn
    }

    /// One event to the sessions and request texts, and the change it made to the activity log.
    private func apply(_ event: SessionEvent) {
        let key = event.sessionKey
        let before = sessions.snapshot(for: key, at: event.timestamp)
        sessions.apply(event)
        requests.apply(event)
        activity.record(
            before: before, after: sessions.snapshot(for: key, at: event.timestamp), at: event.timestamp, source: .hooks,
            failure: requests.failure(for: key)
        )
    }

    /// Seeds the log with the launch replay; a hook log it could not read is logged, with no text from it.
    private func seedActivity(with outcome: ActivityReplay.Outcome) {
        if outcome.isHookLogUnreadable { log(EngineLogCopy.activityReplayUnreadable) }
        latestHookEvents.merge(outcome.latestHookEvents, uniquingKeysWith: max)
        activity.seed(with: outcome.events)
    }

    /// The launch replay of the hook log's tail, started by the first pass only. It runs detached, beside the pass,
    /// so the actor stays free and the first states are never held up; the pass seeds the log with it when both end.
    private func startActivityReplay(now: Date) -> Task<ActivityReplay.Outcome, Never>? {
        guard !hasStartedActivityReplay else { return nil }
        hasStartedActivityReplay = true
        let hookLog = hookLogURL
        let rotated = rotatedHookLogURL
        return Task.detached(priority: .utility) { ActivityReplay.replay(hookLog: hookLog, rotated: rotated, now: now) }
    }

    /// Keeps the titles of the sessions the machine still holds, then reads the Antigravity summaries of the
    /// conversations seen and still untitled that are due (a title appears a few seconds after the conversation
    /// starts): a final summary settles the id, anything else is read again later, within the ledger's window.
    private func refreshTitles(now: Date) {
        let held = sessions.snapshots(at: now)
        let heldIds = Set(held.map(\.sessionId))
        codexThreadNames = codexThreadNames.filter { heldIds.contains($0.key) }
        antigravitySummaries = antigravitySummaries.filter { heldIds.contains($0.key) }
        guard let summaryReader else { return }
        let candidates = SessionTitling.antigravityLookupIds(sessions: held, known: antigravitySummaries)
        let ids = antigravityTitleLookups.due(Set(candidates), now: now)
        guard !ids.isEmpty else { return }
        let read = summaryReader.summaries(for: ids)
        antigravitySummaries.merge(read) { _, read in read }
        for id in ids {
            if read[id]?.isFinal == true {
                antigravityTitleLookups.settle(id)
            } else {
                antigravityTitleLookups.answeredEmpty(id, at: now)
            }
        }
    }

    /// Nothing cached and no pass writing the archive: it is consistent, so its figures are read now, to be shown
    /// while the pass runs. A failure leaves the cache empty (the pass and the next state read again).
    private func readFiguresBeforeFirstPass(now: Date) {
        guard passesInFlight == 0, figures.cached == nil else { return }
        do {
            _ = try figures.figures(now: now)
        } catch {
            log("archive figures before the first pass: \(ErrorText.short(error))")
        }
    }

    private func record(_ changes: ArchiveChanges) {
        pendingChanges = pendingChanges?.merged(with: changes) ?? changes
    }

    /// The cached figures while a pass runs; otherwise re-read as the pending changes require (cached when none).
    private func currentFigures(now: Date) throws -> ArchiveFigures {
        guard passesInFlight == 0 else { return figures.cached ?? .none }
        guard let changes = pendingChanges else { return try figures.figures(now: now) }
        let updated = try figures.figures(now: now, after: changes)
        pendingChanges = nil
        return updated
    }

    // MARK: Agents state file

    private static func loadClaudeAgents(from url: URL, log: (String) -> Void) -> ClaudeAgentsRecord {
        guard let record = JSONStateFile.load(ClaudeAgentsRecord.self, from: url, log: log) else { return ClaudeAgentsRecord() }
        guard record.version == AppConstants.claudeAgentsStateVersion else {
            log("\(url.lastPathComponent): version \(record.version) ignored, starting empty")
            return ClaudeAgentsRecord()
        }
        return record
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
