# Console agenti — Fase 2 (Codex) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a Codex connector to the Edge dashboard:
- Codex quotas, read through the official `codex app-server` over stdio;
- Codex sessions, from user hooks in `~/.codex/hooks.json` plus the rollouts the dashboard already reads;
- an explicit `edge-dashboard-hook setup` / `teardown`, which shows a diff and asks before it writes any agent configuration.

**Architecture:**
- **DashboardCore (tested) gets:**
  - the app-server message framing and decoders;
  - a long-lived stdio JSON-RPC connection;
  - a quota service with its poll schedule;
  - a multi-provider hook relay and parser;
  - a pure Codex `hooks.json` patcher;
  - a common `AgentIntegrationInstaller` and a pure text diff.
- **The app gets:**
  - a Codex quota poller, wired like the `claude agents` poller;
  - status copy on the quota card.
- **The CLI gets:** `hook codex <Event>`, `setup` and `teardown`.
- **What stays:** the engine, SQLite, ingestion, the rollout parser and the Claude integration. They are extended, not replaced.

**Tech Stack:** Swift 6.4 with strict concurrency, SwiftUI with AppKit, Swift Testing, SQLite. No new dependencies.

**Spec:**
- **Design:** `docs/superpowers/specs/2026-12-08-multi-provider-console-design.md`, sections "Adattatori", "Relay degli hook" and "Fasi", item 2.
- **Requirements:** `docs/superpowers/specs/2026-12-08-specifica-agenti-mac.md`, §4 "Quote e freschezza", §4 "Esecuzione e trasporto" and §6 "Connettore Codex".
- **Homebrew design:** `docs/superpowers/specs/2026-12-08-homebrew-distribution-design.md`, section "setup / teardown". This phase builds the agent part of `setup` and `teardown`; the Homebrew plan adds the LaunchAgent part later.
- **Phase 1 leftovers:** `docs/superpowers/notes/2026-12-08-phase1-carryover.md`.

Where this plan and the design disagree, the design wins.

**Evidence gathered on Mauro's Mac (2026-12-08, codex-cli 0.174.0-alpha.17):**
- **Binary:** `/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex`, a `/bin/sh` wrapper that `exec`s `../CodexCLI.app/Contents/MacOS/codex`. It is not in `PATH`.
- **Handshake:** `codex app-server` answers `initialize` in 0.03 s. `account/read` and `account/rateLimits/read` together take about 3.5 s, which is network time.
- **Idle cost:** the idle server costs about 0 CPU and about 75 MB RSS. Closing stdin makes it exit.
- **Rate limits:** `rateLimitsByLimitId.codex` holds `primary` (300 min) and `secondary` (10080 min). `usedPercent` is an integer and `resetsAt` is epoch seconds.
- **Loaded threads:** `thread/loaded/list` on our own server returns `[]`. It knows nothing of sessions opened elsewhere, so sessions come from hooks and rollouts.
- **Hooks:** the feature is stable and on. `~/.codex/hooks.json` does not exist yet.
- **Hook trust:** new hooks are skipped until the user trusts them with `/hooks` in Codex.
- **Session IDs:** in a rollout's `session_meta`, `payload.session_id` equals `payload.id`, the thread ID. A hook's `session_id` is expected to equal it. This is verified live after setup (controller step).
- **Fixtures:** anonymised fixtures and the used schema files are in `Tests/DashboardCoreTests/Fixtures/codex/`, with a `VERSION` file and `schema-0.174.0-alpha.17/`.

**Hooks documentation (learn.chatgpt.com/docs/hooks):**
- `hooks.json` is `{"hooks": {"<PascalCaseEvent>": [{"matcher"?: ..., "hooks": [{"type":"command","command":...,"async":bool,"timeout":seconds}]}]}}`.
- Common stdin fields: `session_id`, `transcript_path`, `cwd`, `hook_event_name`, `model`. Event-specific ones include `turn_id`, `tool_name`, `tool_use_id`, `tool_input`, `source`, `reason`, `agent_id` and `agent_type`.
- Exit 0 with no output is neutral.
- `SessionEnd` always runs synchronously (default timeout 1 s, maximum 3 s).
- Plain-text stdout is invalid for `Stop` and `SubagentStop`.

## Global Constraints

- **External configuration:**
  - `~/.codex/config.toml` is never touched.
  - `~/.codex/hooks.json` changes only through `setup` / `teardown`, after the user sees the diff and confirms.
  - Never use `--dangerously-bypass-hook-trust`, and never write Codex trust records.
- **App-server use:**
  - The dashboard never calls `thread/start`, `turn/start` or any other method that starts model work.
  - Allowed methods: `initialize`, the `initialized` notification, `account/read`, `account/rateLimits/read`. Incoming notifications: `account/rateLimits/updated` and `account/updated`.
  - `initialized` is sent only after the `initialize` response arrives.
  - JSON-RPC IDs keep their type, number or string.
  - A server request (it has both an `id` and a `method`) gets a JSON-RPC error `-32601` reply. It is never ignored.
  - Nothing is written to the server's stdin except protocol messages.
- **Process ownership:**
  - The dashboard starts its own `codex app-server`, one at a time.
  - On stop it closes stdin, waits `AppConstants.codexShutdownGrace` (0.5 s), sends SIGTERM to the process group, then SIGKILL after `AppConstants.credentialReadKillGrace`.
  - It never signals any other Codex process.
- **Quota polling:**

  | Condition | Behaviour |
  |---|---|
  | Window visible | every 60 s (`AppConstants.codexQuotaVisibleInterval`) |
  | Window hidden | every 300 s (`codexQuotaHiddenInterval`) |
  | Displays asleep | no reads, and the server is closed |
  | Display wake | one read at once |
  | Request | timeout 15 s (`codexRequestTimeout`); one in flight at a time |
  | Failures | backoff ×2 (`usagePollBackoffFactor`) up to 1800 s (`usagePollMaxBackoff`) |
  | Clock set back | delays clamp to `0...interval` (lesson M4) |

  `account/rateLimits/read` is sent with params `{"excludeResetCreditDetails": true}`.
- **Quota semantics:**
  - Show the bucket `codex` from `rateLimitsByLimitId`. When that map is absent or null, fall back to `rateLimits`.
  - Windows of 300 min map to `fiveHour` and 10080 min to `weekly`. Others are not shown, and the README lists that as partial.
  - A window missing `resetsAt` or `windowDurationMins` is dropped.
  - A negative `usedPercent` is a decoding error and makes no reading.
  - Never synthesise 100% after a reset (the existing `resetSinceObserved` handles it).
  - A sparse `account/rateLimits/updated` merges into the last read snapshot: null or absent windows keep the previous value.
- **Codex integration status:**

  | Situation | Status |
  |---|---|
  | Binary not found | `.notInstalled` |
  | `account` null | `.loginRequired` |
  | API-key, Bedrock or GCP account | `.quotaNotApplicable` (new case) |
  | Undecodable envelope | `.unsupportedVersion` |
  | Process exit, timeout or RPC error | `.transientError(short)` |

  A transient error keeps the last reading. The existing stale rules apply, and the status never becomes "zero".
- **Hook relay:**
  - `edge-dashboard-hook hook codex <Event>` reads stdin up to `AppConstants.hookStdinLimit` (1 MiB). It records `{"ts","event","provider":"codex","payload"}` and always exits 0.
  - It prints `{}` only for Codex `Stop` and `SubagentStop`, and nothing otherwise.
  - Claude lines keep their current shape: no `provider` key, which means Claude.
- **Payload privacy (Ruling R7 of phase 1):** keep only `session_id`, `cwd`, `hook_event_name`, `tool_name`, `message`, `notification_type`, `agent_id`, plus the new `turn_id`, `source`, `reason` and `agent_type`. Never keep `prompt`, `tool_input`, `tool_response`, `last_assistant_message` or `transcript_path`.
- **Copy:**
  - Italian UI copy goes in `Sources/EdgeDashboard/Constants/Copy*.swift`.
  - CLI strings go in Core `Constants/` (Italian).
  - Exact strings:
    - source label `codexAppServer`: "letta dall'app server Codex";
    - `.notInstalled` (Codex): "Codex non trovato";
    - `.loginRequired`: "Accedi a Codex per leggere le quote";
    - `.unsupportedVersion`: "Versione di Codex non supportata";
    - `.quotaNotApplicable`: "Account API: nessuna quota di abbonamento";
    - setup prompt: "Applicare a <path>? [s/N] ";
    - nothing to change: "<Nome>: già configurato";
    - Codex follow-up: "Codex: apri Codex ed esegui /hooks per approvare i nuovi hook.".
- **Dev standards:**
  - constants in `Constants/`, types in `Types/`, errors in `Errors/`, no magic values;
  - small files;
  - pure rules in Core with tests;
  - the app target has no tests.
- **Phase-1 rules still binding:** session states and colours; the hook and agents precedence fixed in phase 1 (R1, R5, I1); "dati datati" semantics.
- **Safety for implementers:**
  - Never write `~/.codex`, `~/.claude`, `~/.gemini`, `~/Applications`, `~/Library/LaunchAgents` or `~/Library/Application Support/EdgeDashboard`.
  - Never run `scripts/install.sh` / `uninstall.sh`, `launchctl`, or the `dist/` app.
  - Never write any defaults domain.
  - Never run a real `codex app-server` in tests; use the fake script.
  - Manual runs use `EDGE_DASHBOARD_DATA_DIR=<scratch>`.

## Review Focus

1. **The Codex app updates or crashes while the dashboard runs.** The app-server exits, pending requests fail, the next read restarts it with backoff, and the card keeps the last reading marked stale. It never goes blank or shows 0%. Pinned in Task 3: `serverExitKeepsLastReadingAndRestartsWithBackoff`.
2. **A signed-out or API-key Codex account.** The card shows the status line ("Accedi a Codex…" / "Account API…"), never a 100% or 0% ring. Pinned in Task 1 (decoder) and Task 3: `signedOutAccountReportsLoginRequiredWithoutReading`.
3. **A permission wait while the rollout keeps writing.** `token_count` heartbeats and an earlier `function_call` must not pull a waiting Codex session back to "Al lavoro". `PostToolUse` after approval does. Pinned in Task 4: `rolloutHeartbeatsDoNotEndACodexPermissionWait`.
4. **A pre-existing `~/.codex/hooks.json`** with the user's own hooks, other top-level keys, unusual but valid shapes, or invalid JSON. Their entries survive, invalid JSON is refused untouched, and teardown removes only ours. Pinned in Task 5: `codexPatcherPreservesForeignHooksAndKeys`, `setupRefusesInvalidHooksJSON`.
5. **The file changes between the diff and the "s".** If another tool edits `hooks.json` after the preview, apply refuses and asks to run setup again. Pinned in Task 5: `applyRefusesWhenFileChangedSinceReview`.

---

### Task 1: Core — app-server messages, quota and account decoding

**Files:**
- Create:
  - `Sources/DashboardCore/Types/CodexAppServer.swift`: `JSONRPCID`, `CodexAppServerMessage`, `CodexAccountState`, `CodexRateLimitsSnapshot`, `CodexRateLimitWindow`.
  - `Sources/DashboardCore/Parsing/CodexAppServerDecoder.swift`: framing, plus the account and rate-limit decoders.
  - `Sources/DashboardCore/Constants/CodexAppServerKeys.swift`: method names, JSON keys, client info, the limit id `codex`, error code `-32601`.
  - `Sources/DashboardCore/Errors/CodexAppServerError.swift`.
  - `Tests/DashboardCoreTests/CodexAppServerDecoderTests.swift`.
- Modify:
  - `Sources/DashboardCore/Types/Limits.swift`: add `QuotaSource.codexAppServer`. `isProviderFetch` becomes true for `.anthropicAPI` and `.codexAppServer`.
  - `Sources/DashboardCore/Types/IntegrationStatus.swift`: add case `quotaNotApplicable`.
  - `Sources/DashboardCore/State/QuotaSelection.swift`: replace `apiEnabled: Bool` with `disabledSources: Set<QuotaSource>` in `primary` and `divergence`.
  - `DashboardStateBuilder.build` and `DashboardEngine`: thread `disabledSources` through. `setAnthropicAPIEnabled(false)` means `[.anthropicAPI]`.
  - `Sources/EdgeDashboard/Constants/CopyConsole.swift`: `quotaSource(.codexAppServer)` = "letta dall'app server Codex", plus the exhaustive switches over `IntegrationStatus`.
  - Tests: `QuotaSelectionTests` and `DashboardStateBuilderTests`.

**Interfaces:**
- Produces:
  - `public enum JSONRPCID: Hashable, Sendable, Codable { case number(Int64), string(String) }`
  - `public enum CodexAppServerMessage: Equatable, Sendable { case response(id: JSONRPCID, result: Data), error(id: JSONRPCID?, code: Int, message: String), notification(method: String, params: Data), serverRequest(id: JSONRPCID, method: String, params: Data) }`. `params` and `result` are the raw JSON bytes of that member (`null` → `Data("null".utf8)`).
  - `enum CodexAppServerDecoder`:
    - `static func message(from line: Data) throws(CodexAppServerError) -> CodexAppServerMessage`;
    - `static func account(from result: Data) throws(CodexAppServerError) -> CodexAccountState`;
    - `static func rateLimits(from data: Data) throws(CodexAppServerError) -> CodexRateLimitsSnapshot`. It takes either a read `result` or an `updated` notification `params`.
  - `public enum CodexAccountState: Equatable, Sendable { case chatgpt(plan: String), apiKey, otherProvider(String), signedOut }`
  - `public struct CodexRateLimitWindow: Equatable, Sendable { usedPercent: Int; windowMinutes: Int?; resetsAt: Date? }`
  - `public struct CodexRateLimitsSnapshot: Equatable, Sendable { primary: CodexRateLimitWindow?; secondary: CodexRateLimitWindow?; limitReached: Bool }`, with:
    - `func merging(_ update: CodexRateLimitsSnapshot) -> CodexRateLimitsSnapshot` (non-nil windows replace);
    - `func providerLimits(observedAt: Date) -> ProviderLimits?` (`source: .codexAppServer`; nil when neither window maps).
  - `public enum CodexAppServerError: Error, Equatable { case unsupportedFormat(String), rpc(code: Int, message: String), timedOut, processExited(Int32), launchFailed(String), lineTooLong }`
  - `QuotaSelection.primary(readings:disabledSources:now:)` and `divergence(readings:disabledSources:now:)`.

- [ ] **Step 1: Write the failing tests** in `CodexAppServerDecoderTests` (fixtures under `Fixtures/codex/`):
  - **Framing:**
    - `frameClassifiesResponseErrorNotificationAndServerRequest`: `{"id":1,"result":{}}` gives `.response(.number(1), …)`. `{"id":"a","error":{"code":-32600,"message":"x"}}` gives `.error(.string("a"), -32600, "x")`. `{"method":"account/updated","params":{}}` gives `.notification`. `{"id":7,"method":"item/tool/requestUserInput","params":{}}` gives `.serverRequest(.number(7), …)`.
    - `frameRejectsNonObjectAndMissingMembers`: `[]`, `{}` and `{"id":1}` throw `.unsupportedFormat`.
  - **Account:**
    - `accountDecodesChatGPTPlan`: fixture `account-read-chatgpt-0.174.0-alpha.17.json` (its `result`) gives `.chatgpt(plan: "team")`.
    - `accountSignedOutAndAPIKey`: `account-read-signed-out.json` gives `.signedOut`; `account-read-api-key.json` gives `.apiKey`; `{"account":{"type":"gcp"},"requiresOpenaiAuth":false}` gives `.otherProvider("gcp")`.
  - **Rate limits:**
    - `rateLimitsReadPrefersCodexBucket`: fixture `rate-limits-read-0.174.0-alpha.17.json` gives primary 0% (300 min, resets 1796785065) and secondary 17% (10080 min).
    - `providerLimits` gives `fiveHour.usedPercent == 0`, `weekly.usedPercent == 17`, `source == .codexAppServer`, with `resetsAt` = `Date(timeIntervalSince1970: 1796785065)`.
    - `rateLimitsFallsBackToSingleBucketWhenMapAbsent`: `rateLimitsByLimitId` null gives the `rateLimits` windows.
    - `rateLimitsDropsUnknownDurationsAndIncompleteWindows`: a 60-min window and one with null `resetsAt` give `providerLimits` nil.
    - `rateLimitsRejectsNegativePercent`: `usedPercent: -1` throws `.unsupportedFormat`.
    - `sparseUpdateMergesIntoLastSnapshot`: `rate-limits-updated-sparse.json` merged into the read fixture gives primary 4%, secondary still 17%.
    - `unknownFieldsAreIgnored`: extra keys at every level decode.
  - **Selection** (in `QuotaSelectionTests`):
    - `codexAppServerReadingWinsOverRolloutWhileFresh`: a fresh `.codexAppServer` beats a newer `.codexRollout`. A stale one (> `staleLimitsAge`) doesn't.
    - `disabledAnthropicDoesNotDropCodexFetch`: `disabledSources: [.anthropicAPI]` still selects `.codexAppServer`.

- [ ] **Step 2: Run** `swift test --filter "CodexAppServerDecoderTests|QuotaSelectionTests"`. Expected: FAIL (types missing).

- [ ] **Step 3: Implement** the types, decoder, constants and error, and migrate the `apiEnabled` → `disabledSources` call sites.
  - Decode with `JSONSerialization` plus tolerant lookups, so that unknown keys and new enum values never throw.
  - Keep the raw member bytes with `JSONSerialization.data(withJSONObject:)` and `.fragmentsAllowed`.

- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: all green.

- [ ] **Step 5: Commit**: `feat(core): Codex app-server message and quota decoding`.

---

### Task 2: Core — app-server stdio connection

**Files:**
- Create:
  - `Sources/DashboardCore/Integration/CodexAppServerConnection.swift`;
  - `Sources/DashboardCore/Integration/LineSplitter.swift`;
  - `Sources/DashboardCore/Integration/CodexBinaryLocator.swift`;
  - `Tests/DashboardCoreTests/Fixtures/codex/fake-app-server.sh` (executable);
  - `Tests/DashboardCoreTests/CodexAppServerConnectionTests.swift`;
  - `Tests/DashboardCoreTests/LineSplitterTests.swift`.
- Modify:
  - `Sources/DashboardCore/Constants/AppConstants.swift`: `codexRequestTimeout = 15`, `codexLineLimit = 4 MiB`, `codexShutdownGrace = 0.5`;
  - `CodexAppServerKeys`: the binary candidates and the `CODEX_BINARY` env key.

**Interfaces:**
- Consumes: `CodexAppServerDecoder.message(from:)`, `CodexAppServerError`, `JSONRPCID` (Task 1).
- Produces:
  - `struct LineSplitter { init(limit: Int); mutating func append(_ chunk: Data) -> [Result<Data, CodexAppServerError>] }`:
    - complete lines without the `\n`;
    - a partial tail kept;
    - a line over `limit` yields `.failure(.lineTooLong)` once and is discarded up to its newline.
  - `enum CodexBinaryLocator { static func locate() -> URL? }`. The internal testable form is `locate(environment:home:isExecutable:)`. Candidates, in order:
    1. env `CODEX_BINARY`;
    2. `~/.local/bin/codex`;
    3. `/opt/homebrew/bin/codex`;
    4. `/usr/local/bin/codex`;
    5. `/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex`;
    6. `/Applications/Codex.app/Contents/Resources/codex`.
  - `public actor CodexAppServerConnection`:
    - `init(executable: URL, arguments: [String] = ["app-server"], requestTimeout: TimeInterval = AppConstants.codexRequestTimeout, lineLimit: Int = AppConstants.codexLineLimit)`;
    - `func start() async throws(CodexAppServerError)`: launch, send `initialize` with clientInfo `{name:"edge_dashboard", title:"Edge Dashboard", version: <CodexAppServerKeys.clientVersion>}`, await its response, then send `{"method":"initialized","params":{}}`;
    - `func request(_ method: String, params: Data?) async throws(CodexAppServerError) -> Data`: result bytes. IDs come from an increasing `Int64` counter; an `.error` reply throws `.rpc`, and the timeout throws `.timedOut`;
    - `nonisolated let notifications: AsyncStream<CodexAppServerMessage>`: notifications only. Server requests are answered with `{"id":<same>,"error":{"code":-32601,"message":"not supported"}}` and not yielded;
    - `var isRunning: Bool`;
    - `func close() async`: the shutdown sequence from Global Constraints. It finishes the stream and fails pending requests with `.processExited`.
  - Process exit at any time fails every pending request with `.processExited(status)` and finishes `notifications`.

- [ ] **Step 1: Write the failing tests.**
  - `LineSplitterTests`:
    - `splitsChunksAcrossBoundaries`: `{"a":` then `1}\n{"b":2}\n` gives 2 lines;
    - `oversizedLineFailsOnceAndRecovers`;
    - `emptyLinesAreSkipped`.
  - `CodexBinaryLocatorTests`, in the existing `ProcessRunnerTests` style:
    - `envOverrideWins`;
    - `fallsBackToChatGPTBundle` (only the ChatGPT path is executable).
  - `CodexAppServerConnectionTests`. The fake server is a `/bin/sh` script driven by env `FAKE_MODE`. It appends every line it receives to `$FAKE_LOG`, then replies:
    - `handshakeSendsInitializedOnlyAfterInitializeResponse`: the log shows `initialize` first, then `initialized` after the fake's reply, even when the fake delays its reply 0.3 s;
    - `requestMatchesResponsesById`: two concurrent requests answered in reverse order each get their own result;
    - `stringIdsAreEchoedVerbatim`: the decoder keeps `.string`;
    - `serverRequestGetsMethodNotFoundReply`: the fake sends `{"id":"srv-1","method":"x","params":{}}`, and the log contains `"id":"srv-1"` with `-32601`;
    - `notificationsAreStreamed`;
    - `processExitFailsPendingRequests`: the fake exits 3 mid-request, so the request throws `.processExited(3)` and the stream finishes;
    - `requestTimesOut`: `requestTimeout: 0.3` with a fake that never answers throws `.timedOut`;
    - `closeTerminatesProcessGroup`: the fake spawns `sleep 30 &`; after `close()` no process from that group remains (check with `kill(-pgid, 0)` returning `ESRCH`).

- [ ] **Step 2: Run** `swift test --filter "LineSplitterTests|CodexAppServerConnectionTests|CodexBinaryLocator"`. Expected: FAIL.

- [ ] **Step 3: Implement.**
  - Use `Process` with stdin, stdout and stderr pipes. stderr is drained and discarded into an `OutputBuffer` capped at 64 KiB.
  - Use the same process-group mechanism as `ProcessRunner`; the `kill(-pid, …)` pattern lives in `ProcessRunner.swift:88-98`.
  - Read stdout on a dedicated handle with `readabilityHandler` → `LineSplitter`, and hop into the actor.
  - Never block the actor on I/O.

- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: all green, with no leftover `sleep` processes (`pgrep -f fake-app-server` empty).

- [ ] **Step 5: Commit**: `feat(core): Codex app-server stdio connection`.

---

### Task 3: Core + App — Codex quota service, status and cards

**Files:**
- Create:
  - `Sources/DashboardCore/Types/CodexQuota.swift`: `CodexQuotaOutcome`;
  - `Sources/DashboardCore/State/CodexQuotaPollSchedule.swift`;
  - `Sources/DashboardCore/State/CodexQuotaService.swift`;
  - `Sources/DashboardCore/State/QuotaCardStatus.swift`;
  - `Sources/EdgeDashboard/Services/CodexQuotaPoller.swift`;
  - Tests: `CodexQuotaPollScheduleTests.swift`, `CodexQuotaServiceTests.swift` and `QuotaCardStatusTests.swift`.
- Modify:
  - `AppConstants`: `codexQuotaVisibleInterval = 60`, `codexQuotaHiddenInterval = 300`;
  - `DashboardEngine`: add `applyCodexQuota`;
  - `Sources/EdgeDashboard/Services/DashboardViewModel.swift`: add `applyCodexQuota`;
  - `AppController`: create, start, update and stop the poller exactly like `agentsPoller`;
  - `QuotaCard.swift` and `QuotaText.swift`: show the status line;
  - `CopyConsole.swift`: the status strings from Global Constraints. This also fixes the carry-over "Codex `.notInstalled` card says 'nessuna lettura'".

**Interfaces:**
- Consumes: `CodexAppServerConnection`, `CodexBinaryLocator`, the decoders (Tasks 1–2), `DisplayPresence`, the `ClaudeAgentsPoller` pattern, `DashboardEngine.storeLimits`.
- Produces:
  - `public enum CodexQuotaOutcome: Equatable, Sendable { case binaryMissing, account(CodexAccountState), limits(ProviderLimits), failure(CodexAppServerError) }`. Its `var integrationStatus: IntegrationStatus` follows the Global Constraints table. `.limits` maps to `.ready`.
  - `enum CodexQuotaPollSchedule { static func delay(lastReadAt: Date?, now: Date, visible: Bool, displaysAsleep: Bool, failures: Int) -> TimeInterval? }`:
    - nil while asleep;
    - 0 if never read;
    - otherwise `min(interval · 2^failures, 1800)` minus the elapsed time, clamped to `0...that`.
  - `public actor CodexQuotaService`:
    - `init(locate: @Sendable () -> URL?, connect: @Sendable (URL) -> CodexAppServerConnection, now: @Sendable () -> Date, apply: @Sendable (CodexQuotaOutcome) async -> Void)`;
    - `func readNow() async` does, in order:
      1. connect if needed;
      2. `account/read {"refreshToken":false}` on each new connection;
      3. a non-ChatGPT account → apply `.account` and stop there;
      4. otherwise `account/rateLimits/read {"excludeResetCreditDetails":true}` → apply `.limits`, or the `.failure`;
    - `func suspend() async` closes the connection;
    - `var failures: Int`;
    - it listens to `notifications`:
      - `account/rateLimits/updated` → merge into the last snapshot → apply `.limits`;
      - `account/updated` → re-run `account/read`;
    - on a connection failure it drops the connection, so the next read restarts it.
  - `public enum QuotaCardStatus: Equatable { case notInstalled, loginRequired, unsupportedVersion, quotaNotApplicable, needsSetup }`, with `static func make(status: IntegrationStatus, hasReading: Bool) -> QuotaCardStatus?`:
    - nil for `.ready`, `.disabled` and `.transientError` (the stale rules handle those);
    - a status for the others, even with an old reading, except that `.loginRequired` with a reading still shows the reading plus the line.
  - `DashboardEngine.applyCodexQuota(_ outcome: CodexQuotaOutcome, now: Date) throws -> DashboardState`: stores `.limits` via `storeLimits` and sets `reportedIntegrations[.codex]`.
  - `DashboardViewModel.applyCodexQuota(_:) async`.
  - `@MainActor final class CodexQuotaPoller { init(apply:); start(presence:); update(_:); stop() }`. It calls `suspend()` when the displays sleep.

- [ ] **Step 1: Write the failing tests.**
  - **Schedule:**
    - `visibleHiddenAsleepIntervals` (60, 300, nil);
    - `failuresBackOffUpToMax` (2 failures visible → 240; 10 failures → 1800);
    - `clockSetBackNeverWaitsMoreThanOneInterval`.
  - **Service**, using the fake script from Task 2 with modes `ok`, `signedOut`, `apiKey`, `exitAfterInit`, `sparseUpdate`, `badEnvelope`:
    - `okReadAppliesCodexAppServerLimits`;
    - `signedOutAccountReportsLoginRequiredWithoutReading`;
    - `apiKeyAccountReportsQuotaNotApplicable`;
    - `binaryMissingReportsNotInstalled`;
    - `badEnvelopeReportsUnsupportedVersion`;
    - `sparseUpdateNotificationMergesAndApplies`;
    - `serverExitKeepsLastReadingAndRestartsWithBackoff`: the first read succeeds; the fake exits; the next read gives `.failure(.processExited)`, `failures == 1`, and no `.limits` with an empty snapshot; a later read starts a new process;
    - `neverSendsTurnOrThreadMethods`: the fake log contains only `initialize`, `initialized`, `account/read` and `account/rateLimits/read`;
    - `suspendClosesTheProcess`.
  - **Card status:**
    - `statusLineForEachIntegrationState`;
    - `transientErrorKeepsReadingWithoutStatusLine`.
  - **Engine** (in `DashboardEngineTests`): `applyCodexQuotaStoresReadingAndStatus` → `state.limits[.codex]?.source == .codexAppServer` and `state.integrations[.codex] == .ready`.

- [ ] **Step 2: Run** the filtered tests. Expected: FAIL.

- [ ] **Step 3: Implement.**
  - The app poller mirrors `ClaudeAgentsPoller`: a `Task.sleep(delay)` loop, `update` on presence changes, and a read at once on display wake.
  - The card draws the status line under the provider name, in the same style as `needsSetup`.

- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green. Also run `.build/release/EdgeDashboard --render-preview <scratch>`; add a `PreviewData` variant with Codex `.loginRequired` and check that render.

- [ ] **Step 5: Commit**: `feat: Codex quotas from the app-server with integration status`.

---

### Task 4: Core + CLI — multi-provider hook relay and Codex events

**Files:**
- Create:
  - `Sources/DashboardCore/Types/HookInvocation.swift`: `HookInvocation`, and `CodexHookEvent` (raw values are the PascalCase event names);
  - `Tests/DashboardCoreTests/HookInvocationTests.swift`;
  - `Tests/DashboardCoreTests/Fixtures/codex/hook-events.jsonl` (anonymised, one line per Codex event).
- Modify:
  - `Sources/edge-dashboard-hook/main.swift`: dispatch through `HookInvocation`, write the response bytes;
  - `HookEventRecorder.swift`: add a provider and the stdin limit;
  - `HookEventParser.swift`: provider-aware mapping;
  - `ClaudeIntegrationKeys.swift`: keep the kept-field list (or move it to a shared `HookRelayKeys` if cleaner);
  - `Types/Sessions.swift`: add `SessionEvent.Kind.interrupted`;
  - `SessionStateMachine.swift`: `.interrupted` → `idle(since:)`;
  - `AppConstants`: `hookStdinLimit = 1 MiB`;
  - tests: `HookEventParserTests`, `HookCommandTests` and `SessionStateMachineTests`.

**Interfaces:**
- Produces:
  - `public struct HookInvocation: Equatable { provider: Provider; event: String; static func parse(_ arguments: [String]) -> HookInvocation? }`:
    - `["hook","Stop"]` → claude;
    - `["hook","claude","Stop"]` → claude;
    - `["hook","codex","Stop"]` → codex;
    - `["hook"]` → nil.
  - `var responseBody: Data`: `Data("{}\n".utf8)` for codex `Stop` and `SubagentStop`, empty otherwise.
  - `HookEventRecorder.record(provider: Provider, event: String, stdin: Data, paths: SourcePaths, now: Date = Date()) throws`:
    - adds `"provider":"codex"` for Codex only;
    - stdin over `hookStdinLimit` records `payload: {}`;
    - the old `record(event:stdin:paths:now:)` keeps working as Claude.
  - `HookEventParser.parse(line:)` reads `provider` (absent → `.claude`). The Codex mapping:

    | Codex event | `SessionEvent.Kind` | `isFromSubagent` |
    |---|---|---|
    | SessionStart | `.started` | no |
    | SessionEnd | `.ended` | no |
    | UserPromptSubmit | `.promptSubmitted` | no |
    | PreToolUse | `.toolStarted(tool_name ?? "")` | no |
    | PostToolUse | `.toolStarted(tool_name ?? "")` | no |
    | PermissionRequest | `.notification(.permission)` | no |
    | Stop | `.stopped` | no |
    | Interrupt | `.interrupted` | no |
    | SubagentStart | `.heartbeat` | yes |
    | SubagentStop | `.heartbeat` | yes |

    `PostToolUse` means the approved tool ran, so the session is working again. Any other Codex event → nil.

- [ ] **Step 1: Write the failing tests.**
  - `HookInvocationTests`: the parse table above, and `responseBody` per provider and event.
  - `HookEventParserTests`:
    - `codexMappingTable`, driven by the fixture;
    - `linesWithoutProviderStayClaude`;
    - `codexPayloadNeverKeepsPromptOrToolInput`: the recorder line for a `UserPromptSubmit` stdin with `prompt` and `tool_input` has neither key.
  - `SessionStateMachineTests`: `interruptedGoesIdleNotReady`.
  - Engine-level, in `IngestionServiceTests` or `DashboardEngineTests`, with the codex rollout fixture plus hook lines for the same `session_id`:
    - `codexHookAndRolloutMergeIntoOneSession` (one snapshot `codex:<id>`);
    - `rolloutHeartbeatsDoNotEndACodexPermissionWait`: `PermissionRequest` at t, then rollout `token_count` at t+5 s → still `waiting(.permission)`; then `PostToolUse` at t+10 s → `working`.
  - `HookCommandTests`, which run the built binary:
    - `codexStopPrintsEmptyJSONAndExitsZero`;
    - `codexPreToolUsePrintsNothing`;
    - `oversizedStdinStillExitsZeroAndRecordsEmptyPayload` (stdin of 2 MiB);
    - `legacyHookEventFormStillRecordsClaude`.

- [ ] **Step 2: Run** `swift build` then the filtered tests. Expected: FAIL.

- [ ] **Step 3: Implement.**
  - Read stdin with `FileHandle.standardInput.read(upToCount: hookStdinLimit + 1)`.
  - Always exit 0. Write `responseBody` to stdout and nothing else.
  - The usage string becomes `hook [claude|codex] <Event> | statusline | install | uninstall | setup | teardown` (the last two are wired in Task 5).

- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green.

- [ ] **Step 5: Commit**: `feat: Codex hook relay and event mapping`.

---

### Task 5: Core + CLI — `setup` / `teardown` with diff, Codex `hooks.json` installer, README

**Files:**
- Create:
  - `Sources/DashboardCore/Integration/AgentIntegrationInstaller.swift`: the protocol, plus `ConfigChange`;
  - `Sources/DashboardCore/Integration/JSONConfigFile.swift`: read, back up, atomically write and compare, extracted from `ClaudeSettingsInstaller`;
  - `Sources/DashboardCore/Integration/ClaudeIntegrationInstaller.swift`: an adapter over the existing patcher and installer;
  - `Sources/DashboardCore/Integration/CodexHooksPatcher.swift` (pure);
  - `Sources/DashboardCore/Integration/CodexHooksInstaller.swift`;
  - `Sources/DashboardCore/Formatting/ConfigDiff.swift` (pure);
  - `Sources/DashboardCore/Constants/SetupCopy.swift`: the CLI strings;
  - `Sources/edge-dashboard-hook/SetupCommand.swift`;
  - tests: `CodexHooksPatcherTests.swift`, `ConfigDiffTests.swift`, `AgentIntegrationInstallerTests.swift`.
- Modify:
  - `SourcePaths`: add `codexHooks`, with the default `$CODEX_HOME/hooks.json`, falling back to `~/.codex/hooks.json`, and the env override `EDGE_DASHBOARD_CODEX_HOOKS`; add `codexHooksBackup` = path + `.edge-dashboard.bak`; update `IngestionSandbox`;
  - `ClaudeSettingsPatcher.isDashboardCommand`: also recognise `hook claude` and `hook codex`;
  - `main.swift`: wire `setup` and `teardown`;
  - `IntegrationError`: add `changedSinceReview(path:)`;
  - `HookCommandTests`;
  - `README.md`:
    - a "Configurare gli agenti" section (`setup` / `teardown`, `--only`, `--dry-run`, `--yes`, and `/hooks` in Codex);
    - the "Capacità" table, Codex row:
      - quotas from the app-server (bucket `codex`, 5 h and 7 d);
      - sessions from hooks plus rollouts;
      - permission waits from `PermissionRequest`;
      - partial: other buckets and windows not shown; questions (`request_user_input`) not observed by hooks; no direct control.

**Interfaces:**
- Consumes: `HookInvocation` names (Task 4) and `ClaudeSettingsInstaller` / `ClaudeSettingsPatcher`.
- Produces:
  - `public struct ConfigChange: Equatable { target: Provider; path: String; before: String?; after: String?; backupPath: String }`. `after == nil` means delete the file.
  - `public protocol AgentIntegrationInstaller { var target: Provider { get }; func planSetup(hookBinary: String) throws -> ConfigChange?; func planTeardown() throws -> ConfigChange?; func apply(_ change: ConfigChange) throws }`:
    - a plan returns nil when nothing would change;
    - `apply` re-reads the file and throws `IntegrationError.changedSinceReview` unless the content still equals `before` byte for byte;
    - it backs up once (only if the file exists and the backup doesn't), then writes atomically, keeping symlink and permissions.
  - `enum CodexHooksPatcher`:
    - `install(into: [String: Any], hookBinary: String) -> [String: Any]`: per `CodexHookEvent` except `PreModelRequest`, `PostModelRequest`, `PreCompact` and `PostCompact`, it appends `{"hooks":[{"type":"command","command":"'<bin>' hook codex <Event>","async":true,"timeout":5}]}`. `SessionEnd` gets `"async": false, "timeout": 3`. There is no `matcher` key. Other keys and foreign groups are untouched; our stale-path entries are replaced;
    - `uninstall(from:) -> [String: Any]`: removes only ours and drops emptied groups and events. A result of `{}` or `{"hooks":{}}` means delete the file.
  - `enum ConfigDiff { static func unified(before: String?, after: String?, path: String, context: Int = 3) -> String }`. It is an LCS line diff with `---`/`+++`/`@@` headers, and it reports a missing file as `/dev/null`.
  - CLI:
    - `edge-dashboard-hook setup [--only claude|codex] [--dry-run] [--yes]` and `teardown [same]`;
    - per target, in the order claude then codex, it plans, prints the diff, then "<Nome>: già configurato" when nil;
    - unless `--dry-run`, it prompts "Applicare a <path>? [s/N] " on stdin; `s`, `si`, `sì`, `y` and `yes` accept, anything else skips;
    - it applies and reports per target; a failure doesn't undo targets already applied;
    - Codex setup ends with "Codex: apri Codex ed esegui /hooks per approvare i nuovi hook.";
    - exit codes: 0, `EX_SOFTWARE` if any target failed, `EX_USAGE` on bad arguments;
    - `install` and `uninstall` stay as they are.

- [ ] **Step 1: Write the failing tests.**
  - `ConfigDiffTests`:
    - `newFileDiffAgainstDevNull`;
    - `contextAndHunkHeaders`;
    - `identicalTextsGiveEmptyDiff`.
  - `CodexHooksPatcherTests`:
    - `installAddsTenEventsAsyncExceptSessionEnd`;
    - `installIsIdempotent`;
    - `codexPatcherPreservesForeignHooksAndKeys`: an existing `{"description":"mine","hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}` keeps its group and its description;
    - `staleBinaryPathIsReplaced`;
    - `uninstallRemovesOnlyOursAndDeletesEmptyFile`.
  - `AgentIntegrationInstallerTests` (temp dir):
    - `setupRefusesInvalidHooksJSON`: the file `[1,2]` throws `invalidSettings`, and the file is unchanged;
    - `applyRefusesWhenFileChangedSinceReview`;
    - `applyBacksUpOnceAndWritesAtomically`;
    - `teardownOfMissingFileIsNoChange`.
  - `HookCommandTests`, with env overrides for both paths:
    - `setupDryRunPrintsBothDiffsAndWritesNothing`;
    - `setupOnlyCodexWithYesWritesHooksJSON`;
    - `setupAnswerNoLeavesFiles`;
    - `teardownOnlyCodexRestoresForeignHooks`.

- [ ] **Step 2: Run** `swift build` then the filtered tests. Expected: FAIL.

- [ ] **Step 3: Implement.**
  - `ClaudeIntegrationInstaller` reuses `ClaudeSettingsPatcher.install` and `uninstall` (statusLine restore included) through `JSONConfigFile`.
  - `ClaudeSettingsInstaller` keeps its public API, now implemented on `JSONConfigFile`.
  - Pretty JSON goes through the same serializer options as today, so diffs are stable.

- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green. Then run `EDGE_DASHBOARD_CODEX_HOOKS=<scratch>/hooks.json .build/debug/edge-dashboard-hook setup --only codex --dry-run` and check that the printed diff creates 10 events.

- [ ] **Step 5: Commit**: `feat: setup/teardown with diff and Codex hooks.json installer`.

---

## Controller steps after Task 5 (not for implementers)

1. On Mauro's Mac, run `edge-dashboard-hook setup --only codex --dry-run` with the real `~/.codex/hooks.json` path. Show Mauro the diff, and apply only after his OK.
2. Validate without running anything: start our app-server and call `hooks/list` with `cwds: [<home>]`. Expect 10 dashboard hooks with no errors, and handler keys accepted (`timeout` vs `timeoutSec`). If keys are rejected, fix the patcher before going on.
3. Mauro trusts the hooks with `/hooks` in Codex.
4. Live check:
   - two Codex sessions started outside the dashboard;
   - a permission request shown amber, then cleared;
   - hook `session_id` equal to the rollout id (one row, not two);
   - Stop shows "Risposta pronta";
   - the Codex card shows "letta dall'app server Codex".
5. CPU check with the poller active: app CPU stays within the phase-1 figures, and the app-server stays at about 0 CPU idle.
