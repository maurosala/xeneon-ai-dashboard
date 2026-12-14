import CoreGraphics
import Foundation

public enum AppConstants {
    // Session state expiry (seconds)
    public static let finishedWaitExpiry: TimeInterval = 2 * 3600
    /// Ruling R10: a permission/question wait with no event for that session for this long becomes idle.
    public static let blockedWaitExpiry: TimeInterval = 12 * 3600
    public static let workingIdleExpiry: TimeInterval = 10 * 60
    public static let recentSessionWindow: TimeInterval = 24 * 3600
    /// A session whose process is gone (`Liveness.noProcess`) drops out of the list this long after.
    public static let deadSessionRetention: TimeInterval = 24 * 3600

    /// A ready answer (P2) or a failure (P1) keeps its supervision priority this long after it happened (seconds).
    public static let readyPriorityWindow: TimeInterval = 10 * 60

    // Activity Stream (in memory only)
    /// Activity events kept (`ActivityLog`); over it, the oldest go.
    public static let activityLogCapacity = 200
    /// Events the ticker lists (primary ones, newest first).
    public static let tickerEventCount = 10
    /// Events the detail lists under "RECENT ACTIVITY" (a session's, tool changes included) and the overview
    /// (everyone's state changes), newest first.
    public static let detailRecentEventCount = 5
    /// Requests whose NEW tag already glowed, remembered so a rebuilt row does not glow again (`RequestHighlights`);
    /// over it the oldest are forgotten. In memory only.
    public static let requestHighlightMemory = 256
    /// At launch the stream is rebuilt from at most this many bytes at the end of the hook log (512 KB), the rotated
    /// file included when the current one is shorter (`ActivityReplay`).
    public static let activityReplayBytes = 524_288

    // Statistics
    public static let statsDays = 14
    public static let topProjectsCount = 3
    /// Recent tokens (sliding windows, shown without official limits) are re-read by a refresh at most this often
    /// when no new usage arrived (seconds).
    public static let recentTokensMaxAge: TimeInterval = 60

    // Limits
    /// An official limit observed longer ago than this is shown as an estimate, with "~" (seconds).
    public static let staleLimitsAge: TimeInterval = 30 * 60
    /// A quota window whose reset is before this instant (2000-01-01T00:00:00Z) has not started: Antigravity sends
    /// `reset_time` "1970-01-01T00:00:00Z" for a group never used (`LimitWindow.isNotYetUsed`).
    public static let notYetUsedResetCutoff = Date(timeIntervalSince1970: 946_684_800)
    /// Codex threads whose name lookup ended (a name, an RPC error or a cap), remembered at most; the threads still
    /// being asked are bounded the same way (`TitleLookupLedger`).
    static let codexThreadNameAskLimit = 512
    /// A Codex thread answered with a null name is asked again at later polls, at most this many times in all.
    static let codexThreadNameMaxEmptyAnswers = 5
    /// `thread/read` exchanges that broke (timeout, exit, oversized line) before a thread is no longer asked.
    static let codexThreadNameMaxFailures = 2
    /// A session title is looked up for at most this long after the dashboard first saw the session (seconds).
    static let titleLookupWindow: TimeInterval = 10 * 60
    /// An untitled Antigravity conversation is read again from the summaries DB at most this often (seconds).
    static let antigravityTitleLookupInterval: TimeInterval = 45
    /// Antigravity conversations whose lookup ended, or still being looked up, remembered at most.
    static let antigravityTitleLookupLimit = 512
    public static let secondsPerMinute: TimeInterval = 60

    // Quota burn (`QuotaBurn`)
    /// The current burn rate is the mean over the last this long (seconds).
    public static let burnCurrentSpan: TimeInterval = 30 * 60
    /// The burn sparkline covers the last this long (seconds).
    public static let burnChartSpan: TimeInterval = 3 * 3600
    /// One sparkline bucket covers this long (seconds).
    public static let burnBucketSpan: TimeInterval = 10 * 60
    /// Sparkline buckets: `burnChartSpan / burnBucketSpan`.
    public static let burnBucketCount = 18
    /// A burn rate from this many %/h up is shown as a whole number; below it, with one decimal (`BurnFormatter`).
    public static let burnWholeNumberFrom = 9.95
    /// Quota samples older than this are dropped from the store (seconds).
    public static let quotaSampleRetention: TimeInterval = 24 * 3600
    /// A sample with the same percentage as the last one, closer than this, is a duplicate (seconds).
    public static let quotaSampleDuplicateSpan: TimeInterval = 60
    /// Two fresh readings of one window differing by more than this many percentage points are "divergent".
    public static let quotaDivergenceThreshold: Double = 5

    // Rendering
    /// Largest side, in pixels, of a layer image the GPU accepts (Metal texture limit on Apple silicon): larger
    /// layer contents come out blank or blurry.
    public static let maxLayerTexturePixels: Double = 16_384

    // Timing (seconds)
    public static let ingestDebounce: TimeInterval = 0.5
    /// The serial queue ingestion passes run on (`IngestionWorker`).
    static let ingestionQueueLabel = "com.maurosala.xeneon-ai-dashboard.ingestion"
    public static let clockTick: TimeInterval = 5

    // Anthropic usage polling (seconds)
    public static let usagePollInterval: TimeInterval = 300
    /// Backoff after 429/5xx/network errors grows by this factor at each failure, up to the cap.
    public static let usagePollBackoffFactor: TimeInterval = 2
    public static let usagePollMaxBackoff: TimeInterval = 1800
    /// A Claude turn that ended asks the limits again, but never sooner than this after the last request.
    public static let usageTurnEndMinInterval: TimeInterval = 60
    /// After a wake from sleep the poll waits this long, so the network has time to come back.
    public static let usageWakePollDelay: TimeInterval = 5
    /// The first network error after start or wake is retried once after this long, before the normal backoff.
    public static let usageFirstErrorRetryDelay: TimeInterval = 30
    public static let usageRequestTimeout: TimeInterval = 10
    public static let credentialReadTimeout: TimeInterval = 5
    /// The Claude Code token is renewed when it has expired or expires within this long, and only when the usage poll
    /// needs it (seconds).
    public static let claudeTokenRefreshMargin: TimeInterval = 5 * 60
    /// After a renewal that failed (not rejected), no new attempt for this long, except after a wake (seconds).
    public static let claudeTokenRefreshBackoff: TimeInterval = 15 * 60
    /// The token request's deadline (seconds).
    public static let claudeTokenRefreshTimeout: TimeInterval = 15
    /// Time `security` gets to exit after SIGTERM before SIGKILL, when the credential read times out.
    public static let credentialReadKillGrace: TimeInterval = 0.2
    /// The name of the threads that run a subprocess's blocking work (`DedicatedThread`).
    static let subprocessThreadName = "com.maurosala.xeneon-ai-dashboard.subprocess-io"
    public static let millisecondsPerSecond: Double = 1000

    // `claude agents --json --all` polling (seconds, bytes)
    public static let agentsPollVisibleInterval: TimeInterval = 2
    public static let agentsPollHiddenInterval: TimeInterval = 15
    public static let claudeAgentsTimeout: TimeInterval = 5
    public static let claudeAgentsOutputLimit = 1024 * 1024

    /// Longest hook stdin the relay reads; a longer one is recorded with an empty payload.
    public static let hookStdinLimit = 1024 * 1024

    /// Request texts the app keeps in memory (`PendingRequestStore`); over it, the oldest go.
    public static let pendingRequestCap = 64
    /// Claude's async `PreToolUse` and `PermissionRequest` relays each stamp their own time, so the two lines of one
    /// tool call can arrive in either order. Within this many seconds, for the same session and tool, they are one
    /// pair and the permission wait wins (`ClaudePermissionPairing`).
    public static let claudePermissionPairTolerance: TimeInterval = 1

    // Request-text socket between the hook relay and the app (seconds, bytes)
    /// Every `hook` call ends this long after it started (exit 0, its response written): async Claude hooks get no
    /// timeout from Claude.
    public static let hookRelayDeadline: TimeInterval = 2
    /// One `RequestText` JSON object per connection, at most this long; a longer or undecodable one is dropped.
    public static let requestTextMessageLimit = 65_536
    /// The relay gives the whole send (connect and write) up after this long: the app is not reading.
    public static let requestSendTimeout: TimeInterval = 0.25
    /// The listener drops a client that has not sent its whole message and closed within this long.
    public static let requestReadTimeout: TimeInterval = 0.5
    /// Longest socket path, in bytes: `sockaddr_un.sun_path` holds 104 with the terminating NUL.
    public static let unixSocketPathLimit = 103
    /// Owner read and write only.
    static let requestSocketPermissions: mode_t = 0o600
    /// The data dir that holds the socket: owner only (`RequestSocketDirectory`).
    static let requestSocketDirectoryPermissions: mode_t = 0o700
    /// The permission bits of `st_mode` (owner, group, other).
    static let permissionBits: mode_t = 0o777
    /// A refusing socket file is probed this many times before it counts as stale: a live listener with a full
    /// backlog, or one that has bound but not yet called `listen`, refuses for a moment too.
    static let requestSocketProbeAttempts = 3
    /// The pause between two of those probes (seconds).
    static let requestSocketProbeInterval: TimeInterval = 0.02
    /// `accept` errors that mean "no descriptor or buffer free right now": accepting pauses instead of spinning.
    static let requestAcceptPauseErrors: Set<Int32> = [EMFILE, ENFILE, ENOBUFS]
    /// How long accepting pauses after one of those errors (seconds).
    static let requestAcceptPause: TimeInterval = 0.1
    /// Connections the kernel queues before the listener accepts them.
    static let requestSocketBacklog: Int32 = 16
    /// Bytes read from a client at a time.
    static let requestSocketReadChunk = 16 * 1024
    /// The serial queue the listener accepts and reads on, off the main actor.
    static let requestSocketQueueLabel = "com.maurosala.xeneon-ai-dashboard.request-socket"
    /// The queue the relay's deadline fires on (the main thread may be blocked reading stdin).
    static let hookRelayDeadlineQueueLabel = "com.maurosala.xeneon-ai-dashboard.hook-deadline"

    // `codex app-server` connection (seconds, bytes)
    public static let codexRequestTimeout: TimeInterval = 15
    /// Longest stdout line taken from the server; a longer one is dropped as `lineTooLong`.
    public static let codexLineLimit = 4 * 1024 * 1024
    /// On close: time the server gets to exit after its stdin closes, before SIGTERM to its process group.
    public static let codexShutdownGrace: TimeInterval = 0.5
    /// The server's stderr is drained (never shown); at most this much of it is kept.
    static let codexStderrLimit = 64 * 1024
    /// The serial queue that writes to the server's stdin, off the connection actor.
    static let codexStdinQueueLabel = "com.maurosala.xeneon-ai-dashboard.codex-stdin"

    // Provider quota polling, Codex app-server and agy (seconds); failures back off by `usagePollBackoffFactor` up to
    // `usagePollMaxBackoff`
    public static let providerQuotaVisibleInterval: TimeInterval = 60
    public static let providerQuotaHiddenInterval: TimeInterval = 300

    // `agy usage --json`: one read's deadline (seconds) and the most stdout kept (bytes)
    public static let antigravityRequestTimeout: TimeInterval = 15
    public static let antigravityOutputLimit = 262_144

    // Limit windows (minutes)
    public static let fiveHourMinutes = 300
    public static let weeklyMinutes = 10080

    // Data file names
    public static let databaseFileName = "dashboard.sqlite"
    public static let hookEventsFileName = "hook-events.jsonl"
    public static let claudeLimitsFileName = "claude-limits.json"
    public static let originalStatusLineFileName = "original-statusline.json"
    /// Saved `SessionStateMachine`, so sessions (above all those waiting for permission) survive a restart.
    public static let sessionStateFileName = "sessions.json"
    /// Saved `claude agents` view (`ClaudeAgentsRecord`), next to `sessions.json`.
    public static let claudeAgentsStateFileName = "claude-agents.json"
    /// Version of the `claude-agents.json` format; a file with another version is ignored (start empty).
    public static let claudeAgentsStateVersion = 1
    /// The local socket the relay sends request text to; the app creates it, owner-only.
    public static let requestSocketFileName = "requests.sock"

    // Ingestion
    public static let jsonlExtension = "jsonl"
    public static let codexRolloutPrefix = "rollout-"
    /// `hook-events.jsonl` is rotated to `hook-events.jsonl.1` once more than this many bytes were consumed.
    public static let hookLogRotationBytes: UInt64 = 5 * 1024 * 1024
    public static let rotatedLogSuffix = ".1"
    /// Operation label of a failed rename(2) in `IntegrationError.fileOperation`.
    static let renameOperation = "rename"
    /// Large logs are read and stored in pieces of about this size, bounding memory on the first run.
    public static let ingestReadChunkBytes = 16 * 1024 * 1024

    // Adaptive layout (reference design: the Xeneon Edge strip, 2560×720 points)
    public static let layoutReferenceWidth: CGFloat = 2560
    public static let layoutReferenceHeight: CGFloat = 720
    /// Width/height ratio from which the three-column layout is used.
    public static let wideAspectRatio: CGFloat = 2.2
    /// Below this width (points) the single-column layout is used.
    public static let mediumMinWidth: CGFloat = 900
    public static let minLayoutScale: CGFloat = 0.6
    public static let maxLayoutScale: CGFloat = 1.6

    // Xeneon Edge recognition: a screen whose name contains this text (any case) or with exactly these pixels.
    public static let edgeDisplayName = "XENEON EDGE"
    public static let edgePixelWidth = 2560
    public static let edgePixelHeight = 720
    /// Ruling R13: an Edge that appears this soon after launch (seconds) still gets the window (late enumeration
    /// at login); later, spec §6 applies and the window never jumps on its own.
    public static let launchEdgeGracePeriod: TimeInterval = 120
    /// A Standard or Floating window counts as reachable when at least this much of it (points) is on one screen;
    /// less, and it is moved onto the main screen after a display change.
    public static let windowMinimumVisibleSpan = CGSize(width: 120, height: 60)

    // Compact formatting (English conventions)
    public static let decimalSeparator = "."
    public static let percentSuffix = "%"
    public static let lessThanOneMinute = "<1m"
    public static let minuteSuffix = "m"
    public static let hourSuffix = "h"
    public static let daySuffix = "d"
    /// Fixed locale of the update times, so "HH:mm" stays 24-hour whatever the system settings.
    public static let timestampLocaleIdentifier = "en_US_POSIX"
    /// Token magnitudes, smallest first.
    public static let tokenUnits: [(size: Double, suffix: String)] = [(1e3, "k"), (1e6, "M"), (1e9, "B")]
    /// Scaled values below this keep one decimal ("12,3k"); above it are whole ("123k").
    public static let tokenDecimalLimit: Double = 100

    // The Mac's CPU and memory in the top bar (`SystemLoad`)
    /// Between two reads, while the window is visible and the displays awake.
    public static let systemLoadInterval: TimeInterval = 2
    /// CPU busy share from which the readout turns amber, then red.
    public static let cpuWarningPercent = 80
    public static let cpuCriticalPercent = 95
    /// `kern.memorystatus_vm_pressure_level`: warning and critical (1 is normal).
    public static let kernelPressureWarning: Int32 = 2
    public static let kernelPressureCritical: Int32 = 4
}
