import Foundation
import Observation
import DashboardCore

/// What the dashboard shows, kept current from `DashboardEngine` (which runs off the main thread).
///
/// - `requestRefresh()`: ingest + rebuild. Requests made while one runs are coalesced into one more pass.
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
    @ObservationIgnored private var isRefreshPending = false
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

    func requestRefresh() {
        guard engine != nil else { return }
        guard refreshTask == nil else {
            isRefreshPending = true
            return
        }
        refreshTask = Task { [weak self] in await self?.runRefreshes() }
    }

    private func runRefreshes() async {
        repeat {
            isRefreshPending = false
            await update { engine, now in try await engine.refresh(now: now) }
            isImporting = false
        } while isRefreshPending && !Task.isCancelled
        refreshTask = nil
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

    private func update(_ compute: (DashboardEngine, Date) async throws -> DashboardState) async {
        guard let engine else { return }
        requestCount += 1
        let request = requestCount
        let requestedAt = Date()
        let result: DashboardState
        do {
            result = try await compute(engine, requestedAt)
        } catch {
            result = state.withIngestionError(ErrorText.short(error))
        }
        guard request > appliedRequest else { return }
        appliedRequest = request
        state = result
        now = requestedAt
    }
}
