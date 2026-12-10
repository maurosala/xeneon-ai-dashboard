import Foundation

/// Reads the Antigravity quotas with `agy usage --json` and hands each outcome to `apply` (the app:
/// `DashboardEngine.applyAntigravityQuota`).
///
/// - `readNow()`: `locate` (none gives `.binaryMissing`); `agy --version`, once per binary path and modification
///   date; below `AntigravityCLIKeys.minimumVersion` gives `.outdated`, without running `usage`; then
///   `agy usage --json`, decoded by `AntigravityUsageDecoder`. Nothing else is ever run: no prompt, no model call.
/// - Single flight: a `readNow()` that arrives during a read joins it.
/// - Versions: only a parsed version is cached. A `--version` text that does not parse is `.outdated` (the binary
///   is not a known `agy`); one that times out, exits non-zero or does not launch is a transient `.failure`, asked
///   again at the next read.
/// - Failures: a timeout, a stdout past the limit, a non-zero exit and a launch failure are transient; a decodable
///   output with no window to show is `.nothingToShow`, no failure; an undecodable one is `.unsupportedFormat`.
/// - `failures` counts consecutive `.failure`s, for the backoff; `.limits` and `.nothingToShow` reset it;
///   `.binaryMissing` and `.outdated` neither count nor reset (the same answer until the user acts).
/// - A failure never applies `.limits`: the engine keeps the last reading, which ages under the stale rules.
/// - No process outlives a read (`ProcessRunner` kills the process group at the deadline or when the read is
///   cancelled), so `suspend()` only waits for the read in flight; `shutDown()` cancels it, waits for its child to be
///   gone, drops its outcome and makes every later read a no-op.
public actor AntigravityQuotaService: ProviderQuotaService {
    public typealias Run = @Sendable (URL, [String]) async -> ProcessResult
    public typealias Apply = @Sendable (AntigravityQuotaOutcome) async -> Void
    private typealias Keys = AntigravityCLIKeys

    /// A binary file as the version cache knows it.
    private struct BinaryIdentity: Equatable {
        let path: String
        let modifiedAt: Date?
    }

    /// The `--version` answer; `version` is `nil` when the text does not parse.
    private struct CheckedVersion {
        let identity: BinaryIdentity
        let version: AntigravityVersion?
        let text: String
    }

    private let locate: @Sendable () -> URL?
    private let run: Run
    private let now: @Sendable () -> Date
    private let apply: Apply

    /// Consecutive failed reads.
    public private(set) var failures = 0
    private var checkedVersion: CheckedVersion?
    private var pendingRead: Task<Void, Never>?
    private var isShutDown = false

    public init(
        locate: @escaping @Sendable () -> URL? = { AntigravityBinaryLocator.locate() },
        run: @escaping Run = { executable, arguments in
            await ProcessRunner.run(
                executable: executable, arguments: arguments,
                timeout: AppConstants.antigravityRequestTimeout, outputLimit: AppConstants.antigravityOutputLimit
            )
        },
        now: @escaping @Sendable () -> Date = { Date() },
        apply: @escaping Apply
    ) {
        self.locate = locate
        self.run = run
        self.now = now
        self.apply = apply
    }

    /// One read; returns once its outcome was applied.
    public func readNow() async {
        if let pendingRead { return await pendingRead.value }
        let read = Task { await self.read() }
        pendingRead = read
        await read.value
        pendingRead = nil
    }

    /// Displays asleep: waits for the read in flight, after which no process is left.
    public func suspend() async {
        await pendingRead?.value
    }

    /// Quitting: cancels the read in flight (`ProcessRunner` then stops the child's process group) and waits for it,
    /// so no `agy` is alive once this returns; no read or outcome from then on.
    public func shutDown() async {
        isShutDown = true
        pendingRead?.cancel()
        await pendingRead?.value
    }

    // MARK: Read

    private func read() async {
        guard !isShutDown else { return }
        let outcome = await fetch()
        guard !isShutDown else { return }
        switch outcome {
        case .failure: failures += 1
        case .limits, .nothingToShow: failures = 0
        case .binaryMissing, .outdated: break
        }
        await apply(outcome)
    }

    private func fetch() async -> AntigravityQuotaOutcome {
        guard let binary = locate() else { return .binaryMissing }
        do throws(AntigravityCLIError) {
            let checked = try await version(of: binary)
            // Not a version: not an `agy` this build knows, so it counts as too old (and is asked again next time).
            guard let version = checked.version, version >= Self.minimumVersion else { return .outdated(checked.text) }
            let output = try Self.stdout(of: await run(binary, Keys.usageArguments))
            guard let limits = try AntigravityUsageDecoder.limits(from: output, observedAt: now()) else {
                return .nothingToShow
            }
            return .limits(limits)
        } catch {
            return .failure(error)
        }
    }

    /// The version of `binary`: cached per path and modification date, asked (`--version`) otherwise.
    private func version(of binary: URL) async throws(AntigravityCLIError) -> CheckedVersion {
        let identity = BinaryIdentity(path: binary.path, modifiedAt: Self.modificationDate(of: binary))
        if let checkedVersion, checkedVersion.identity == identity { return checkedVersion }
        let output = try Self.stdout(of: await run(binary, Keys.versionArguments))
        let text = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let checked = CheckedVersion(identity: identity, version: AntigravityVersion(text), text: text)
        if checked.version != nil { checkedVersion = checked }
        return checked
    }

    // MARK: Helpers

    private static let minimumVersion: AntigravityVersion = {
        guard let version = AntigravityVersion(Keys.minimumVersion) else {
            preconditionFailure("AntigravityCLIKeys.minimumVersion is not a version")
        }
        return version
    }()

    /// stdout of a run that ended normally; the transient failure otherwise.
    private static func stdout(of result: ProcessResult) throws(AntigravityCLIError) -> Data {
        if result.timedOut { throw .timedOut }
        if result.truncated { throw .outputTooLarge }
        if result.status == ProcessRunner.launchFailureStatus {
            throw .launchFailed(String(decoding: result.stderr, as: UTF8.self))
        }
        if result.status != 0 { throw .exited(result.status) }
        return result.stdout
    }

    private static func modificationDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }
}
