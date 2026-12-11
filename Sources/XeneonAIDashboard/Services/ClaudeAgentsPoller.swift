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
    typealias Apply = @MainActor (ClaudeAgentsPollOutcome) async -> Void

    private let apply: Apply
    private var presence = DisplayPresence(isWindowVisible: false, areDisplaysAwake: true)
    private var isRunning = false
    private var lastReadAt: Date?
    private var readTask: Task<Void, Never>?
    private var waitTask: Task<Void, Never>?

    init(apply: @escaping Apply) {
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
        guard isRunning, readTask == nil else { return }
        readTask = Task { [weak self] in await self?.read() }
    }

    private func read() async {
        let outcome: ClaudeAgentsPollOutcome
        if let binary = ClaudeBinaryLocator.locate() {
            let read = await ClaudeAgentsReader.read(executable: binary)
            // Process reads (one per child of each session) run off the main actor.
            outcome = .read(await Task.detached { read.map { ClaudeBackgroundCommandProbe.annotate($0) } }.value)
        } else {
            outcome = .binaryMissing
        }
        // Stopped meanwhile: `stop` already let go of this task.
        guard !Task.isCancelled else { return }
        await apply(outcome)
        guard !Task.isCancelled else { return }
        lastReadAt = Date()
        readTask = nil
        scheduleNext()
    }
}
