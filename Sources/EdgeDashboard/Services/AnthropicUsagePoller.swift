import AppKit
import DashboardCore

/// Asks Anthropic for the Claude limits every few minutes (spec: anthropic-usage-limits). The token is read from
/// the Keychain at each poll, off the main thread, and lives only in local variables of that poll.
/// While `isEnabled` is false the loop does not run: no Keychain read and no network request.
@MainActor
@Observable
final class AnthropicUsagePoller {
    /// Persisted; turning it off stops the loop, turning it on polls immediately.
    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: ShellSettings.anthropicLimitsKey)
            if isStarted { isEnabled ? startLoop() : stopLoop() }
        }
    }
    /// Time of the last stored answer; kept when a later poll fails.
    private(set) var lastSuccess: Date?

    @ObservationIgnored private let reader: ClaudeCredentialReader
    @ObservationIgnored private let client: AnthropicUsageClient
    @ObservationIgnored private let apply: (ProviderLimits) async -> Void
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var schedule = UsagePollSchedule()
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?
    @ObservationIgnored private var isStarted = false

    init(reader: ClaudeCredentialReader = .init(), client: AnthropicUsageClient = .init(),
         apply: @escaping (ProviderLimits) async -> Void) {
        self.reader = reader
        self.client = client
        self.apply = apply
        isEnabled = defaults.object(forKey: ShellSettings.anthropicLimitsKey) == nil
            || defaults.bool(forKey: ShellSettings.anthropicLimitsKey)
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollNow() }
        }
        if isEnabled { startLoop() }
    }

    func stop() {
        isStarted = false
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        stopLoop()
    }

    /// Cancels the current wait and polls right away. Does nothing while disabled.
    func pollNow() {
        guard isStarted, isEnabled else { return }
        startLoop()
    }

    // MARK: Private

    /// Replaces the loop; the new one first waits for the old one to finish, so two never overlap.
    private func startLoop() {
        let previous = loopTask
        previous?.cancel()
        loopTask = Task { [weak self] in
            await previous?.value
            await self?.runLoop()
        }
    }

    /// Cancels but keeps the task: the next `startLoop` still awaits it, so a poll cut short never overlaps a new one.
    private func stopLoop() {
        loopTask?.cancel()
    }

    private func runLoop() async {
        while !Task.isCancelled {
            await pollOnce()
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .seconds(schedule.nextDelay))
        }
    }

    private func pollOnce() async {
        let reader = reader
        let credential = await Task.detached { reader.read() }.value
        guard !Task.isCancelled, schedule.shouldRequest(credential: credential, now: Date()),
              let credential else { return }
        let outcome = await client.fetch(token: credential.accessToken, now: Date())
        // A cancelled poll (stop, toggle off, pollNow) is not a failure: record nothing.
        guard !Task.isCancelled else { return }
        schedule.record(outcome, credential: credential)
        if case .limits(let limits) = outcome {
            await apply(limits)
            lastSuccess = Date()
        }
    }
}
