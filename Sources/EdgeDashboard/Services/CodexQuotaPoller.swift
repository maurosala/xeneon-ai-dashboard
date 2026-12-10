import Foundation
import DashboardCore

/// Reads the Codex quotas through `CodexQuotaService` (its own `codex app-server`), which hands each outcome to
/// `apply` (the view model, then `DashboardEngine.applyCodexQuota`).
///
/// - Timing: `ProviderQuotaPollSchedule.delay`, from the end of the last read, with `presence` from `AnimationGate`
///   (60 s while the window is visible, 300 s while hidden, doubled per consecutive failure up to 1800 s). A
///   presence change re-times the wait; waking the displays reads at once.
/// - Displays asleep: no reads, and the server is closed (`suspend()`); the next read starts a new one.
/// - Quitting: `shutDown()` closes the server at once and returns when it is closed (`CodexQuotaService.shutDown`);
///   the app awaits it before terminating, so the close sequence runs.
/// - One read in flight at a time: a read due meanwhile waits for it to end (the service also joins overlapping reads).
/// - The binary is looked up whenever a server starts, so installing or removing `codex` is noticed without a restart.
@MainActor
final class CodexQuotaPoller {
    typealias Apply = @MainActor @Sendable (CodexQuotaOutcome) async -> Void

    private let service: CodexQuotaService
    private var presence = DisplayPresence(isWindowVisible: false, areDisplaysAwake: true)
    private var isRunning = false
    private var lastReadAt: Date?
    private var failures = 0
    private var readTask: Task<Void, Never>?
    private var waitTask: Task<Void, Never>?

    init(apply: @escaping Apply) {
        service = CodexQuotaService { outcome in await apply(outcome) }
    }

    func start(presence: DisplayPresence) {
        guard !isRunning else { return }
        isRunning = true
        self.presence = presence
        scheduleNext()
    }

    /// Stops reading and closes the server, after any read in flight.
    func stop() {
        cancelReads()
        Task { [service] in await service.suspend() }
    }

    /// Quitting: stops reading and closes the server now, without waiting for a read in flight. Returns once the
    /// server is closed, within its close sequence (`codexShutdownGrace`, then `credentialReadKillGrace` after SIGTERM
    /// and after SIGKILL).
    func shutDown() async {
        cancelReads()
        await service.shutDown()
    }

    /// From `AnimationGate.onPresenceChange`.
    func update(_ newPresence: DisplayPresence) {
        let didWake = !presence.areDisplaysAwake && newPresence.areDisplaysAwake
        let didSleep = presence.areDisplaysAwake && !newPresence.areDisplaysAwake
        presence = newPresence
        if didSleep { Task { [service] in await service.suspend() } }
        if didWake { readNow() } else { scheduleNext() }
    }

    // MARK: Private

    private func cancelReads() {
        isRunning = false
        waitTask?.cancel()
        waitTask = nil
        readTask?.cancel()
        readTask = nil
    }

    private func scheduleNext() {
        waitTask?.cancel()
        waitTask = nil
        guard isRunning, readTask == nil, let delay = ProviderQuotaPollSchedule.delay(
            lastReadAt: lastReadAt, now: Date(), visible: presence.isWindowVisible,
            displaysAsleep: !presence.areDisplaysAwake, failures: failures
        ) else { return }
        waitTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.readNow()
        }
    }

    private func readNow() {
        waitTask?.cancel()
        waitTask = nil
        guard isRunning, readTask == nil else { return }
        readTask = Task { [weak self] in await self?.read() }
    }

    private func read() async {
        await service.readNow()
        let failures = await service.failures
        // Stopped meanwhile: `stop` already let go of this task.
        guard !Task.isCancelled else { return }
        self.failures = failures
        lastReadAt = Date()
        readTask = nil
        scheduleNext()
    }
}
