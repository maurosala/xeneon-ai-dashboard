import Foundation

/// Asks Anthropic for the Claude limits every few minutes (spec: anthropic-usage-limits), and again when a Claude turn
/// ends (`turnEnded`), at most once per `AppConstants.usageTurnEndMinInterval`. Everything with side
/// effects is injected, so the loop is tested with fakes; the app passes the Keychain read, the HTTP client, the
/// store and `Task.sleep`.
///
/// - One poll at a time: `pollNow`, `wake`, `setEnabled(true)` cancel the running loop and start a new one that
///   first awaits the old one, so reads and requests never overlap.
/// - A cancelled poll records nothing (no schedule change, no store, no status), except the outcome of a token renewal
///   it was waiting for, which ran to its end anyway.
/// - The credential (and its token) lives only in the local variables of one poll.
/// - Disabled: the loop does not run, so no Keychain read and no request.
/// - After `start`, `wake` or enabling, the first network error is retried once after
///   `AppConstants.usageFirstErrorRetryDelay` before the normal backoff; a wake first waits `usageWakePollDelay`.
/// - Token renewal (`renew`, Part B): only when the poll needs the token and it has expired or expires within
///   `claudeTokenRefreshMargin`, as `TokenRefreshSchedule` allows (no retry for 15 minutes after a failure except
///   after a wake, none after a refusal until the item changes). A renewed token is used at once; a token still valid
///   is used when its renewal fails; an expired one gives the failure's status (`offline`, `unrecognized`,
///   `refreshRejected`, `cannotSave`). Without `renew` an expired token is `tokenExpired`. Disabled: no read, so no
///   renewal. A token renewed but not saved (`renewedUnsaved`) is used too; its update is `tokenUnsaved`.
public actor UsagePollLoop {
    public typealias Read = @Sendable () async -> ClaudeCredential?
    public typealias Fetch = @Sendable (_ token: String, _ now: Date) async -> UsageFetchOutcome
    /// Stores the limits; true when they were stored.
    public typealias Apply = @Sendable (ProviderLimits) async -> Bool
    /// Throws when cancelled.
    public typealias Sleep = @Sendable (TimeInterval) async throws -> Void
    public typealias Now = @Sendable () -> Date
    public typealias StatusSink = @Sendable (UsagePollStatus) async -> Void
    /// Renews the Claude Code token (`ClaudeTokenRenewer.renew`).
    public typealias Renew = @Sendable () async -> TokenRenewalOutcome

    private let read: Read
    private let fetch: Fetch
    private let apply: Apply
    private let sleep: Sleep
    private let now: Now
    private let onStatus: StatusSink
    private let renew: Renew?

    private var isEnabled: Bool
    private var isStarted = false
    private var schedule = UsagePollSchedule()
    private var refreshSchedule = TokenRefreshSchedule()
    /// Cancelled, never dropped: the next loop awaits it, so a poll cut short never overlaps a new one.
    private var loopTask: Task<Void, Never>?
    private var isQuickRetryArmed = false
    private var nextDelayOverride: TimeInterval?
    /// When the last request was sent; a turn end waits for `usageTurnEndMinInterval` after it.
    private var lastRequestAt: Date?
    /// When the running loop's current wait ends (past while a poll is in flight).
    private var nextPollAt: Date?

    public init(isEnabled: Bool = true, read: @escaping Read, fetch: @escaping Fetch, apply: @escaping Apply,
                sleep: @escaping Sleep, now: @escaping Now, onStatus: @escaping StatusSink, renew: Renew? = nil) {
        self.isEnabled = isEnabled
        self.read = read
        self.fetch = fetch
        self.apply = apply
        self.sleep = sleep
        self.now = now
        self.onStatus = onStatus
        self.renew = renew
    }

    /// Polls right away when enabled, then on the schedule.
    public func start() {
        guard !isStarted else { return }
        isStarted = true
        if isEnabled { restart(after: 0, armsQuickRetry: true) }
    }

    public func stop() {
        isStarted = false
        loopTask?.cancel()
    }

    /// Cancels the current wait and polls right away. Does nothing while stopped or disabled.
    public func pollNow() {
        guard isStarted, isEnabled else { return }
        restart(after: 0, armsQuickRetry: false)
    }

    /// A Claude turn ended, so its usage is in the limits: polls once `usageTurnEndMinInterval` has passed since the
    /// last request, unless a poll is already due by then. Nothing while stopped, disabled or backing off.
    public func turnEnded() { requestRefresh() }

    /// Bring the next read forward while respecting both the minimum request interval and an active backoff.
    public func requestRefresh() {
        guard isStarted, isEnabled, !schedule.isBackingOff else { return }
        let current = now()
        let due = lastRequestAt.map { max(current, $0.addingTimeInterval(AppConstants.usageTurnEndMinInterval)) } ?? current
        if let nextPollAt, nextPollAt <= due { return }
        restart(after: due.timeIntervalSince(current), armsQuickRetry: false)
    }

    /// After a wake from sleep: polls once the network had `usageWakePollDelay` to come back. A token renewal that
    /// failed may be tried again at once.
    public func wake() {
        refreshSchedule.wake()
        guard isStarted, isEnabled else { return }
        restart(after: AppConstants.usageWakePollDelay, armsQuickRetry: true)
    }

    /// Off: stops the loop and reports `.disabled`. On: reports `.waiting` and polls right away.
    public func setEnabled(_ enabled: Bool) async {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        guard enabled else {
            loopTask?.cancel()
            await onStatus(.disabled)
            return
        }
        await onStatus(.waiting)
        // Re-checked: the state may have changed while the status was delivered.
        if isStarted, isEnabled { restart(after: 0, armsQuickRetry: true) }
    }

    // MARK: Private

    private func restart(after delay: TimeInterval, armsQuickRetry: Bool) {
        if armsQuickRetry { isQuickRetryArmed = true }
        nextPollAt = now().addingTimeInterval(delay)
        let previous = loopTask
        previous?.cancel()
        loopTask = Task { [weak self] in
            await previous?.value
            await self?.run(after: delay)
        }
    }

    private func run(after initialDelay: TimeInterval) async {
        do {
            if initialDelay > 0 { try await sleep(initialDelay) }
            while !Task.isCancelled {
                await pollOnce()
                guard !Task.isCancelled else { return }
                let delay = takeNextDelay()
                nextPollAt = now().addingTimeInterval(delay)
                try await sleep(delay)
            }
        } catch {
            // `sleep` throws only when the loop is cancelled (stop, toggle off, pollNow, wake): nothing to do.
            return
        }
    }

    private func pollOnce() async {
        let stored = await read()
        guard !Task.isCancelled else { return }
        guard let stored else {
            await publish(.tokenMissing)
            return
        }
        let credential: ClaudeCredential
        var isUnsaved = false
        switch await usable(stored, now: now()) {
        case .use(let usable): credential = usable
        case .useUnsaved(let usable):
            credential = usable
            isUnsaved = true
        case .stop(let status):
            await publish(status)
            return
        case .cancelled: return
        }
        let requestTime = now()
        // The only other reason not to ask: the endpoint rejected this very token (same expiry).
        guard schedule.shouldRequest(credential: credential, now: requestTime) else {
            await publish(.unauthorized)
            return
        }
        lastRequestAt = requestTime
        let outcome = await fetch(credential.accessToken, requestTime)
        guard !Task.isCancelled else { return }
        record(outcome, credential: credential)
        switch outcome {
        case .limits(let limits):
            // A store that failed is not an update: the status keeps saying when the last one was.
            if await apply(limits) { await publish(isUnsaved ? .tokenUnsaved(updatedAt: now()) : .updated(at: now())) }
        case .unauthorized: await publish(.unauthorized)
        case .rateLimited, .retryLater: await publish(.offline)
        case .failed: await publish(.unrecognized)
        }
    }

    private enum Usability {
        case use(ClaudeCredential)
        /// A renewed token that only this process holds (not saved to the Keychain).
        case useUnsaved(ClaudeCredential)
        case stop(UsagePollStatus)
        case cancelled
    }

    /// The credential to ask with: `read` itself, or a renewed one when it is due and `refreshSchedule` allows it.
    private func usable(_ read: ClaudeCredential, now requestTime: Date) async -> Usability {
        guard let renew, ClaudeTokenRefreshPolicy.needsRefresh(expiresAt: read.expiresAt, now: requestTime) else {
            return read.expiresAt > requestTime ? .use(read) : .stop(.tokenExpired)
        }
        let outcome: TokenRenewalOutcome
        switch refreshSchedule.decision(for: read, now: requestTime) {
        case .hold(let last):
            outcome = last
        case .renew:
            outcome = await renew()
            // Recorded even when this poll was cancelled meanwhile: the renewal ran to its end (its own task), so its
            // back-off or refusal must hold for the next poll.
            refreshSchedule.record(outcome, credential: read, now: now())
            guard !Task.isCancelled else { return .cancelled }
        }
        if case .renewed(let renewed) = outcome { return .use(renewed) }
        if case .renewedUnsaved(let renewed) = outcome { return .useUnsaved(renewed) }
        return read.expiresAt > now() ? .use(read) : .stop(Self.status(after: outcome))
    }

    private static func status(after failure: TokenRenewalOutcome) -> UsagePollStatus {
        switch failure {
        case .rejected: .refreshRejected
        case .cannotSave: .cannotSave
        case .offline: .offline
        case .failed, .renewed, .renewedUnsaved: .unrecognized
        }
    }

    /// The first network error after start/wake/enable gets one quick retry and does not count for the backoff.
    private func record(_ outcome: UsageFetchOutcome, credential: ClaudeCredential) {
        defer { isQuickRetryArmed = false }
        if isQuickRetryArmed, outcome == .retryLater {
            nextDelayOverride = AppConstants.usageFirstErrorRetryDelay
        } else {
            schedule.record(outcome, credential: credential)
        }
    }

    private func takeNextDelay() -> TimeInterval {
        defer { nextDelayOverride = nil }
        return nextDelayOverride ?? schedule.nextDelay
    }

    private func publish(_ status: UsagePollStatus) async {
        guard !Task.isCancelled else { return }
        await onStatus(status)
    }
}
