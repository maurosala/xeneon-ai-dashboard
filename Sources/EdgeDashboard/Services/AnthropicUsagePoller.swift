import AppKit
import DashboardCore

/// MainActor adapter of `UsagePollLoop` (spec: anthropic-usage-limits): the persisted toggle, the wake observer,
/// the production closures (Keychain read off the main thread, HTTP client, store, `Task.sleep`, the Claude Code token
/// renewal) and the status the menu shows. The polling and renewal rules live, tested, in `UsagePollLoop` and
/// `ClaudeTokenRenewer`.
@MainActor
@Observable
final class AnthropicUsagePoller {
    /// Persisted; off stops the loop (no Keychain read, no request, no token renewal), on polls immediately.
    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: ShellSettings.anthropicLimitsKey)
            let enabled = isEnabled
            send { await $0.setEnabled(enabled) }
            onEnabledChange?(enabled)
        }
    }
    /// Each toggle change (Ruling R2: the engine's `setAnthropicAPIEnabled`).
    @ObservationIgnored var onEnabledChange: ((Bool) -> Void)?
    private(set) var status: UsagePollStatus
    /// Time of the last stored answer; kept, and shown, when a later poll fails.
    private(set) var lastSuccess: Date?

    /// The menu lines for the current status (Italian copy, `Copy.anthropicLimitsLines`).
    var menuStatusLines: [String] {
        Copy.anthropicLimitsLines(status: status, lastSuccess: lastSuccess, now: Date())
    }

    /// When the limits shown were read from Anthropic, for the telemetry line; `nil` while disabled.
    var telemetryUpdatedAt: Date? {
        status.latestUpdate(lastSuccess: lastSuccess)
    }

    @ObservationIgnored private let loop: UsagePollLoop
    @ObservationIgnored private let statusUpdates: AsyncStream<UsagePollStatus>
    @ObservationIgnored private let defaults: UserDefaults
    /// Commands reach the loop in the order they were given.
    @ObservationIgnored private var commandTask: Task<Void, Never>?
    @ObservationIgnored private var statusTask: Task<Void, Never>?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    init(reader: ClaudeCredentialReader = .init(), client: AnthropicUsageClient = .init(),
         refresher: OAuthTokenRefresher = .init(), writer: ClaudeCredentialWriter = .init(),
         defaults: UserDefaults = .standard, apply: @escaping UsagePollLoop.Apply) {
        let enabled = defaults.object(forKey: ShellSettings.anthropicLimitsKey) == nil
            || defaults.bool(forKey: ShellSettings.anthropicLimitsKey)
        let (statusUpdates, statusSink) = AsyncStream.makeStream(of: UsagePollStatus.self)
        // `security` blocks until it exits: the Keychain read and write never run on an actor's executor.
        let renewer = ClaudeTokenRenewer(
            readItem: { await Task.detached { reader.readItem() }.value },
            refresh: { refreshToken in await refresher.refresh(refreshToken: refreshToken) },
            prepare: { size in await Task.detached { writer.prepare(itemSize: size) }.value },
            write: { json, target in await Task.detached { writer.write(json, to: target) }.value }
        )
        loop = UsagePollLoop(
            isEnabled: enabled,
            // `security` blocks until it exits: never on the loop's executor.
            read: { await Task.detached { reader.read() }.value },
            fetch: { token, now in await client.fetch(token: token, now: now) },
            apply: apply,
            sleep: { try await Task.sleep(for: .seconds($0)) },
            now: { Date() },
            onStatus: { statusSink.yield($0) },
            renew: { await renewer.renew() }
        )
        self.statusUpdates = statusUpdates
        self.defaults = defaults
        status = enabled ? .waiting : .disabled
        isEnabled = enabled
    }

    func start() {
        guard statusTask == nil else { return }
        statusTask = Task { [weak self, statusUpdates] in
            for await status in statusUpdates { self?.receive(status) }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.send { await $0.wake() } }
        }
        send { await $0.start() }
    }

    func stop() {
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        send { await $0.stop() }
    }

    // MARK: Private

    private func receive(_ newStatus: UsagePollStatus) {
        status = newStatus
        if case .updated(let date) = newStatus { lastSuccess = date }
    }

    private func send(_ command: @escaping @Sendable (UsagePollLoop) async -> Void) {
        let previous = commandTask
        let loop = loop
        commandTask = Task {
            await previous?.value
            await command(loop)
        }
    }
}
