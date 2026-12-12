import Foundation
import DashboardCore

/// Reads `claude agents --json --all` (`ClaudeAgentsReader`, the binary from `ClaudeBinaryLocator`) and hands each
/// outcome to `apply` (the view model, then `DashboardEngine.applyClaudeAgents`).
///
/// - Timing: `AgentsPollSchedule.delay`, from the end of the last read, with `presence` from `AnimationGate`
///   (2 s while the window is visible, 15 s while hidden, none while the displays sleep). A presence change re-times
///   the wait; waking the displays reads at once.
/// - One read in flight at a time: a read due meanwhile waits for it to end.
/// - The binary is looked up on every read, so installing or removing `claude` is noticed without a restart; none
///   found gives `ClaudeAgentsPollOutcome.binaryMissing`.
@MainActor
final class ClaudeAgentsPoller {
    typealias Read = @Sendable () async -> ClaudeAgentsPollOutcome
    typealias Apply = @MainActor (ClaudeAgentsPollOutcome) async -> Void

    private let apply: Apply
    private let readOutcome: Read
    private var presence = DisplayPresence(isWindowVisible: false, areDisplaysAwake: true)
    private var isRunning = false
    private var lastReadAt: Date?
    private var readTask: Task<Void, Never>?
    private var waitTask: Task<Void, Never>?

    init(readOutcome: @escaping Read = { await ClaudeAgentsPoller.readFromCLI() }, apply: @escaping Apply) {
        self.readOutcome = readOutcome
        self.apply = apply
    }

    func start(presence: DisplayPresence) {
        guard !isRunning else { return }
        isRunning = true
        self.presence = presence
        scheduleNext()
    }

    func stop() {
        isRunning = false
        waitTask?.cancel()
        waitTask = nil
        readTask?.cancel()
        readTask = nil
    }

    /// From `AnimationGate.onPresenceChange`.
    func update(_ newPresence: DisplayPresence) {
        let didWake = !presence.areDisplaysAwake && newPresence.areDisplaysAwake
        presence = newPresence
        if didWake { readNow() } else { scheduleNext() }
    }

    func requestRefresh() {
        readNow()
    }

    // MARK: Private

    private func scheduleNext() {
        waitTask?.cancel()
        waitTask = nil
        guard isRunning, readTask == nil, let delay = AgentsPollSchedule.delay(
            lastReadAt: lastReadAt, now: Date(),
            visible: presence.isWindowVisible, displaysAsleep: !presence.areDisplaysAwake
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
        readTask = Task { [weak self] in await self?.read() }
    }

    private func read() async {
        let outcome = await readOutcome()
        // Stopped meanwhile: `stop` already let go of this task.
        guard !Task.isCancelled else { return }
        await apply(outcome)
        guard !Task.isCancelled else { return }
        lastReadAt = Date()
        readTask = nil
        scheduleNext()
    }

    private nonisolated static func readFromCLI() async -> ClaudeAgentsPollOutcome {
        guard let binary = ClaudeBinaryLocator.locate() else { return .binaryMissing }
        let result = await ClaudeAgentsReader.read(executable: binary)
        // The probe runs off the main actor.
        return .read(result.map { ClaudeBackgroundCommandProbe.annotate($0) })
    }
}
