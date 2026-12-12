import Foundation
import DashboardCore

/// Polls one provider's quotas through its `ProviderQuotaService` (`CodexQuotaService`: its own `codex app-server`;
/// `AntigravityQuotaService`: `agy usage --json`), which hands each outcome to the view model.
///
/// - Timing: `ProviderQuotaPollSchedule.delay`, from the end of the last read, with `presence` from `AnimationGate`
///   (60 s while the window is visible, 300 s while hidden, doubled per consecutive failure up to 1800 s). A
///   presence change re-times the wait; waking the displays reads at once.
/// - Displays asleep: no reads, and the service is suspended (`suspend()`: the Codex server is closed, the next read
///   starts a new one).
/// - Quitting: `shutDown()` stops the service at once and returns when nothing of it is left running; the app awaits
///   it before terminating, so the Codex close sequence runs and no `agy` read outlives the app.
/// - One read in flight at a time: a read due meanwhile waits for it to end (the service also joins overlapping reads).
/// - The binary is looked up at each read (Codex: whenever a server starts), so installing or removing it is noticed
///   without a restart.
@MainActor
final class ProviderQuotaPoller<Service: ProviderQuotaService> {
    private let service: Service
    private var presence = DisplayPresence(isWindowVisible: false, areDisplaysAwake: true)
    private var isRunning = false
    private var lastReadAt: Date?
    private var failures = 0
    private var readTask: Task<Void, Never>?
    private var waitTask: Task<Void, Never>?
    private var suspension: Task<Void, Never>?

    init(service: Service) {
        self.service = service
    }

    func start(presence: DisplayPresence) {
        guard !isRunning else { return }
        isRunning = true
        self.presence = presence
        scheduleNext()
    }

    /// Stops reading and suspends the service (the Codex server is closed), after any read in flight.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        waitTask?.cancel()
        waitTask = nil
        suspendReads()
    }

    /// Quitting: stops reading and shuts the service down now, without waiting for a read in flight to end on its own.
    /// Returns once nothing of it is left running: the Codex server closed within its close sequence
    /// (`codexShutdownGrace`, then `credentialReadKillGrace` after SIGTERM and after SIGKILL), an `agy` read cancelled
    /// and its process gone.
    func shutDown() async {
        isRunning = false
        waitTask?.cancel()
        waitTask = nil
        readTask?.cancel()
        readTask = nil
        await service.shutDown()
        await suspension?.value
    }

    /// From `AnimationGate.onPresenceChange`.
    func update(_ newPresence: DisplayPresence) {
        let didWake = !presence.areDisplaysAwake && newPresence.areDisplaysAwake
        let didSleep = presence.areDisplaysAwake && !newPresence.areDisplaysAwake
        presence = newPresence
        if didSleep, isRunning { suspendReads() }
        if didWake { readNow() } else { scheduleNext() }
    }

    func requestRefresh() {
        guard failures == 0 else { return }  // Keep the scheduled retry during backoff.
        readNow()
    }

    // MARK: Private

    private func suspendReads() {
        let previous = suspension
        let read = readTask
        read?.cancel()
        readTask = nil
        suspension = Task { [service] in
            await previous?.value
            await read?.value
            await service.suspend()
        }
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
        guard isRunning, presence.areDisplaysAwake, readTask == nil else { return }
        let resumeAfter = suspension
        readTask = Task { [weak self] in await self?.read(after: resumeAfter) }
    }

    private func read(after suspension: Task<Void, Never>?) async {
        // A fast wake can request a read before the previous sleep closed the service.
        await suspension?.value
        guard !Task.isCancelled else { return }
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
