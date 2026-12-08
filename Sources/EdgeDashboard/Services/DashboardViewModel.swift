import Foundation
import Observation
import DashboardCore

/// What the dashboard shows, kept current from `DashboardEngine` (which runs off the main thread).
///
/// - `requestRefresh(_:)`: ingest + rebuild. Requests made while one runs are coalesced into one more pass,
///   whose scope covers them all (`IngestionScope.merged(with:)`).
/// - Clock tick (`AppConstants.clockTick`): updates `now` and asks the engine for a rebuild without ingesting,
///   so durations and expiry (working → idle, finished → idle) move on even when no file changes.
/// - Results are applied in the order they were requested, so a slow rebuild cannot overwrite a newer refresh.
@MainActor
@Observable
final class DashboardViewModel {
    private(set) var state: DashboardState = .empty
    private(set) var now = Date()
    /// `true` until the first refresh completes (the first import of the whole history can take a minute).
    private(set) var isImporting = true

    @ObservationIgnored private var engine: DashboardEngine?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var pendingScope: IngestionScope?
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var requestCount = 0
    @ObservationIgnored private var appliedRequest = 0

    /// Opens the archive, starts the first import and the clock. An archive that cannot be opened is shown as an error.
    func start(paths: SourcePaths) {
        do {
            engine = try DashboardEngine.open(paths: paths)
        } catch {
            isImporting = false
            state = state.withIngestionError(ErrorText.short(error))
            return
        }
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
        while let scope = pendingScope, !Task.isCancelled {
            pendingScope = nil
            await update { engine, now in try await engine.refresh(now: now, scope: scope) }
            isImporting = false
        }
        refreshTask = nil
    }

    /// Stores limits read from Anthropic and shows the merged result, in order with refreshes.
    /// - Returns: true when the limits were stored.
    func applyLimits(_ limits: ProviderLimits) async -> Bool {
        await update { engine, now in try await engine.storeLimits(limits, now: now) }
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
        // A running refresh publishes a fresh state itself; rebuilding meanwhile would only queue behind it.
        guard refreshTask == nil else { return }
        await update { engine, now in try await engine.rebuild(now: now) }
    }

    /// - Returns: false when there is no engine or `compute` threw.
    @discardableResult
    private func update(_ compute: (DashboardEngine, Date) async throws -> DashboardState) async -> Bool {
        guard let engine else { return false }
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
        state = result
        now = requestedAt
        return succeeded
    }
}
