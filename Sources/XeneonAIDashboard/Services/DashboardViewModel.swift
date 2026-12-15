import Foundation
import Observation
import DashboardCore

/// What the dashboard shows, kept current from `DashboardEngine` (which runs off the main thread).
///
/// - `requestRefresh(_:)`: ingest, then rebuild. Requests made while one runs are coalesced into one more pass,
///   whose scope covers them all (`IngestionScope.merged(with:)`). The pass does not hold the engine: `claude agents`
///   reads and limits are shown while it runs (the first import takes a minute or more). The rebuild is requested
///   only once the pass is over, so its state is ordered after everything shown during the pass.
/// - Clock tick (`AppConstants.clockTick`): updates `now` and asks the engine for a rebuild without ingesting,
///   so durations and expiry (working → idle, finished → idle) move on even when no file changes or a pass runs.
/// - Results are applied in the order they were requested, so a slow rebuild cannot overwrite a newer refresh.
///   A result equal to the shown state changes nothing, so the 2 s `claude agents` reads redraw only on news.
/// - `visibleState` is `state` for `visibleProviders` (`VisibleProjection`); `detail` is resolved on it by
///   `DetailSelection`, which also unpins a session that vanished or whose provider was hidden. The clock tick
///   re-resolves it too, so AUTO crosses `AppConstants.readyPriorityWindow` even when nothing else changes.
/// - `attention` records the requests on screen at the user's last choice of what to see (`RequestAttention`): a
///   row tap, STATISTICS, SHOW MOST URGENT, a return to AUTO; the requests already waiting at the app start count as
///   seen. `requestHighlights` remembers which NEW tags already glowed, in memory only.
@MainActor
@Observable
final class DashboardViewModel {
    private(set) var state: DashboardState = .empty {
        didSet {
            reproject()
            onSessionsChanged?(state.sessions)
        }
    }
    private(set) var now = Date()
    private(set) var latestHookEvents: [Provider: Date] = [:]
    private(set) var lastIntegrationCheck: [Provider: IntegrationCheck] = [:]
    @ObservationIgnored var onSessionsChanged: (([SessionSnapshot]) -> Void)?
    /// `true` until the first refresh completes (the first import of the whole history can take a minute).
    private(set) var isImporting = true
    /// From `ConsolePreferencesStore`.
    var visibleProviders = ConsolePreferences().visibleProviders {
        didSet {
            guard visibleProviders != oldValue else { return }
            reproject()
        }
    }
    /// What the console shows: only the visible providers.
    private(set) var visibleState: DashboardState = .empty
    /// The "Supervision" preference, from `ConsolePreferencesStore`. A change applies at once: off leaves AUTO for the
    /// overview, on leaves the overview for AUTO; a pinned session or the statistics stay.
    var supervisionEnabled = ConsolePreferences.defaultSupervisionEnabled {
        didSet {
            guard supervisionEnabled != oldValue else { return }
            applySupervisionPreference()
        }
    }
    private(set) var detailMode = DetailSelection.initialMode(
        supervisionEnabled: ConsolePreferences.defaultSupervisionEnabled
    )
    private(set) var detail: DetailContent = .statistics
    /// The requests the user has seen: those that arrived after the last choice are unseen until shown.
    private(set) var attention = RequestAttention(launchedAt: Date())
    /// The NEW tags that already glowed, so a rebuilt row does not glow again. Read by the tags, never observed.
    @ObservationIgnored let requestHighlights = RequestHighlightLedger()

    @ObservationIgnored private var engine: DashboardEngine?
    /// A refresh read the end of a Claude turn (the app asks the Anthropic limits again).
    @ObservationIgnored var onClaudeTurnEnded: (() -> Void)?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var pendingScope: IngestionScope?
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var requestCount = 0
    @ObservationIgnored private var appliedRequest = 0
    /// Handed to the engine before its next computation (Ruling R2: the Anthropic toggle).
    @ObservationIgnored private var pendingAnthropicAPIEnabled: Bool?

    /// Opens the archive, starts the first import and the clock. An archive that cannot be opened is shown as an error.
    /// `anthropicAPIEnabled` (the Anthropic toggle) applies from the first state on.
    func start(paths: SourcePaths, anthropicAPIEnabled: Bool) {
        pendingAnthropicAPIEnabled = anthropicAPIEnabled
        do {
            engine = try DashboardEngine.open(paths: paths)
        } catch {
            isImporting = false
            state = state.withIngestionError(ErrorText.short(error))
            return
        }
        attention = RequestAttention(launchedAt: Date())
        requestRefresh()
        startClock()
    }

    func stop() {
        clockTask?.cancel()
        clockTask = nil
        refreshTask?.cancel()
        refreshTask = nil
    }

    func requestRefresh(_ scope: IngestionScope = .all) {
        guard engine != nil else { return }
        pendingScope = pendingScope?.merged(with: scope) ?? scope
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in await self?.runRefreshes() }
    }

    private func runRefreshes() async {
        while let scope = pendingScope, let engine, !Task.isCancelled {
            pendingScope = nil
            let endedClaudeTurn = await engine.ingest(now: Date(), scope: scope)
            guard !Task.isCancelled else { return }
            if endedClaudeTurn { onClaudeTurnEnded?() }
            let hooks = await engine.latestHookEvents
            if latestHookEvents != hooks { latestHookEvents = hooks }
            await update { engine, now in try await engine.rebuild(now: now) }
            isImporting = false
        }
        refreshTask = nil
    }

    /// Stores limits read from Anthropic and shows the merged result, in order with refreshes.
    /// - Returns: true when the limits were stored.
    func applyLimits(_ limits: ProviderLimits) async -> Bool {
        await update { engine, now in try await engine.storeLimits(limits, now: now) }
    }

    /// Folds a `claude agents` poll into the state, in order with refreshes.
    func applyClaudeAgents(_ outcome: ClaudeAgentsPollOutcome) async {
        lastIntegrationCheck[.claude] = IntegrationCheck(status: outcome.integrationStatus, checkedAt: Date())
        await update { engine, now in try await engine.applyClaudeAgents(outcome, now: now) }
    }

    /// Folds a request text from the hook relay's socket into the state, in order with refreshes. The text stays in
    /// memory (the engine saves nothing of it).
    func applyRequestText(_ text: RequestText) async {
        await update { engine, now in try await engine.applyRequestText(text, now: now) }
    }

    /// Folds a Codex app-server read (reading and integration status) into the state, in order with refreshes.
    func applyCodexQuota(_ outcome: CodexQuotaOutcome) async {
        lastIntegrationCheck[.codex] = IntegrationCheck(status: outcome.integrationStatus, checkedAt: Date())
        await update { engine, now in try await engine.applyCodexQuota(outcome, now: now) }
    }

    /// Folds Codex thread names (`CodexQuotaService`) into the session titles, in order with refreshes.
    func applyCodexThreadNames(_ names: [CodexThreadName]) async {
        await update { engine, now in try await engine.applyCodexThreadNames(names, now: now) }
    }

    /// The ids of `provider`'s sessions shown without a name: what the Codex service asks the app-server about.
    func untitledSessionIds(of provider: Provider) -> Set<String> {
        SessionTitling.untitledSessionIds(of: provider, in: state.sessions)
    }

    func sessionIds(of provider: Provider) -> Set<String> {
        SessionTitling.sessionIds(of: provider, in: state.sessions)
    }

    /// Folds an `agy usage --json` read (reading and integration status) into the state, in order with refreshes.
    func applyAntigravityQuota(_ outcome: AntigravityQuotaOutcome) async {
        lastIntegrationCheck[.antigravity] = IntegrationCheck(status: outcome.integrationStatus, checkedAt: Date())
        await update { engine, now in try await engine.applyAntigravityQuota(outcome, now: now) }
    }

    /// Ruling R2: whether the Anthropic API reading may take precedence (`QuotaSelection`). Shown at once.
    func setAnthropicAPIEnabled(_ enabled: Bool) {
        pendingAnthropicAPIEnabled = enabled
        Task { await update { engine, now in try await engine.rebuild(now: now) } }
    }

    /// Pins the detail on a session (a row tap): updates never move it; only `followAutomatically()` (a second tap on
    /// the row, `ConsoleActions.togglingPin`), the session disappearing or its provider being hidden release it.
    func pin(_ sessionID: String) {
        choose(.pinned(sessionID: sessionID))
    }

    /// STATISTICS (top bar): the detail shows the statistics until a second press or a row tap.
    func showStatistics() {
        choose(.statistics)
    }

    /// Back to following (AUTO): `SupervisionPriority.candidate`, else the overview. With supervision off, the
    /// overview.
    func followAutomatically() {
        choose(.follow)
    }

    /// SHOW MOST URGENT (`DetailSelection.afterShowMostUrgent`): back to AUTO with supervision on, otherwise the most
    /// urgent session pinned. AUTO picks afresh (no `shown` to stay on): the user asked for the most urgent.
    func showMostUrgent() {
        let mode = DetailSelection.afterShowMostUrgent(
            state: visibleState, visible: visibleProviders, now: now, supervisionEnabled: supervisionEnabled
        )
        choose(mode, keepsShown: false)
    }

    /// A choice of what to see: stored, resolved, and the requests on screen now count as seen.
    private func choose(_ mode: DetailMode, keepsShown: Bool = true) {
        attention.userChose(seeing: visibleState.sessions, now: now)
        detailMode = mode
        resolveDetail(shown: keepsShown ? shownSessionID : nil)
    }

    /// AUTO ↔ overview when the preference changes; a pinned session or the statistics are left alone.
    private func applySupervisionPreference() {
        switch (detailMode, supervisionEnabled) {
        case (.follow, false): choose(.overview)
        case (.overview, true): choose(.follow)
        default: resolveDetail()
        }
    }

    private func reproject() {
        visibleState = VisibleProjection.project(state, visible: visibleProviders)
        resolveDetail()
    }

    private func resolveDetail() {
        resolveDetail(shown: shownSessionID)
    }

    private func resolveDetail(shown: SessionSnapshot.ID?) {
        let resolved = DetailSelection.resolve(
            mode: detailMode, state: visibleState, visible: visibleProviders, shown: shown, now: now,
            supervisionEnabled: supervisionEnabled
        )
        if detail != resolved.content { detail = resolved.content }
        if detailMode != resolved.mode { detailMode = resolved.mode }
    }

    /// The session the detail shows now: AUTO stays on it within its priority level.
    private var shownSessionID: SessionSnapshot.ID? {
        if case .session(let session) = detail { session.id } else { nil }
    }

    private func startClock() {
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(AppConstants.clockTick))
                await self?.tick()
            }
        }
    }

    private func tick() async {
        now = Date()
        // The clock alone moves priorities (a ready answer or an error leaves its level after
        // `AppConstants.readyPriorityWindow`), so AUTO is resolved again even when the rebuild changes nothing.
        resolveDetail()
        // Also while a pass runs: the engine is free meanwhile, so expiry keeps moving during a long import.
        await update { engine, now in try await engine.rebuild(now: now) }
    }

    /// - Returns: false when there is no engine or `compute` threw.
    @discardableResult
    private func update(_ compute: (DashboardEngine, Date) async throws -> DashboardState) async -> Bool {
        guard let engine else { return false }
        if let enabled = pendingAnthropicAPIEnabled {
            pendingAnthropicAPIEnabled = nil
            await engine.setAnthropicAPIEnabled(enabled)
        }
        requestCount += 1
        let request = requestCount
        let requestedAt = Date()
        let result: DashboardState
        let succeeded: Bool
        do {
            result = try await compute(engine, requestedAt)
            succeeded = true
        } catch {
            result = state.withIngestionError(ErrorText.short(error))
            succeeded = false
        }
        guard request > appliedRequest else { return succeeded }
        appliedRequest = request
        if result != state {
            // `now` first: the detail is resolved when `state` is set, and AUTO's priority depends on the clock.
            now = requestedAt
            state = result
        }
        return succeeded
    }
}

struct IntegrationCheck {
    let status: IntegrationStatus
    let checkedAt: Date
}
