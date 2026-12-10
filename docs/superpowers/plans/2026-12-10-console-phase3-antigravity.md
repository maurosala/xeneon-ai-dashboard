# Console agenti — Fase 3 (Antigravity) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add an Antigravity connector to the Edge dashboard:
- Antigravity quotas, read with the official `agy usage --json`;
- Antigravity conversations, from user hooks in `~/.gemini/config/hooks.json`;
- `edge-dashboard-hook setup` / `teardown` extended to Antigravity, with the same diff-and-confirm flow as Claude and Codex.

**Architecture:**
- **DashboardCore (tested) gets:**
  - the `agy usage --json` decoder and version check;
  - an Antigravity quota service built on `ProcessRunner`;
  - a quota poll schedule and a service protocol shared by Codex and Antigravity;
  - model groups in `ProviderLimits`;
  - the Antigravity hook relay, privacy filter and event mapping;
  - a pure Antigravity `hooks.json` patcher and its installer.
- **The app gets:** one generic quota poller (Codex and Antigravity), group rows and a window fallback on the quota card, Antigravity status copy.
- **The CLI gets:** `hook antigravity <Event>`, and `setup` / `teardown --only antigravity`.
- **What stays:** engine, SQLite, ingestion, the Claude and Codex integrations. They are extended, not replaced.

**Tech Stack:** Swift 6.4 with strict concurrency, SwiftUI with AppKit, Swift Testing, SQLite. No new dependencies.

**Spec:**
- `docs/superpowers/specs/2026-12-08-multi-provider-console-design.md` (phase 3, relay contract, adapters table, quota cards);
- `docs/superpowers/specs/2026-12-08-specifica-agenti-mac.md` §7 (Antigravity connector).

**Probe of the installed versions (2026-12-10, Mauro's Mac):**
- `agy` 1.5.26 at `/opt/homebrew/bin/agy`: a Homebrew cask wrapper script (`antigravity-cli`). Not on the LaunchAgent `PATH`.
- `agy usage --json`: exit 0 in 2.9 s, 982 bytes, `num_turns: 0` and all token counts 0 (no quota consumed), no process left behind. Envelope: `status: "SUCCESS"`, `command.name: "usage"`, `command.data.groups[]` with `name` and `buckets[]`; a bucket has `id`, `name`, `window` (`"weekly"` observed), `remaining_fraction` (an integer `0` observed: the account had hit its weekly limit), `reset_time` (ISO 8601 UTC). One group observed ("Gemini Models"), weekly only.
- Antigravity.app 2.39.0: its data dir is `~/.gemini/antigravity` (the docs' "App" surface). `~/.gemini/antigravity-ide` does not exist. `~/.gemini/config/hooks.json` does not exist yet.
- Docs ([AG7] hooks page, fetched 2026-12-10):
  - the global file serves App, CLI and IDE;
  - its top-level keys are free hook names, each an object with optional `enabled` and event keys;
  - events: `SessionStart`, `PreInvocation`, `PostInvocation`, `PreToolUse`, `PostToolUse`, `Stop`;
  - `PreToolUse` / `PostToolUse` take `[{"matcher", "hooks":[handler]}]`; the others take handlers directly (the docs' example is inconsistent: verified live by the controller);
  - a handler is `{"type":"command","command","timeout"}` (seconds, default 30); hooks are synchronous, there is no `async`;
  - stdin common fields: `conversationId`, `workspacePaths`, `transcriptPath`, `artifactDirectoryPath`, `modelName`, `lastUserInput`, `hookEventName`, `cwd`; per event: `toolCall{id,name,args}`, `stepIdx`, `error`, `invocationNum`, `initialNumSteps`, `executionNum`, `terminationReason`, `fullyIdle`, `continuationActive`;
  - `transcriptPath` lives under the surface's data dir: `~/.gemini/antigravity` (App), `~/.gemini/antigravity-cli` (CLI), `~/.gemini/antigravity-ide` (IDE).

## Global Constraints

- **External configuration:**
  - `~/.gemini/config/hooks.json` changes only through `setup` / `teardown`, after the user sees the diff and confirms (same flow, prompt and copy as phase 2).
  - Our entry is the top-level key `edge-dashboard`; every other key is untouched. Teardown removes only that key.
  - Commands are built with `DashboardCommandLine.guarded(hookBinary:arguments:)` (`[ -x '<bin>' ] || exit 0; exec '<bin>' <args>`: a no-op when the binary is gone), like Claude and Codex. Never `auto_approve`, never `injectSteps`.
- **Hook relay:**
  - `edge-dashboard-hook hook antigravity <Event>` reads stdin up to `AppConstants.hookStdinLimit` (1 MiB), records `{"ts","event","provider":"antigravity","payload"}` and always exits 0.
  - stdout is exactly `{"decision":"allow"}\n` for `PreToolUse` and `{}\n` for every other Antigravity event, on every path (oversized or invalid stdin, unwritable data dir, unknown event).
  - Handler `timeout`: 5 s (`AntigravityHooksKeys.timeoutSeconds`).
- **Payload privacy (R7, R6):** an Antigravity payload keeps only `conversationId`, `hookEventName`, `cwd`, `workspacePaths`, `modelName`, `stepIdx`, `invocationNum`, `fullyIdle`, `terminationReason`, `continuationActive`, and `toolCall` reduced to `id` and `name`; plus the derived `surface`. Never `lastUserInput`, `toolCall.args`, `transcriptPath`, `artifactDirectoryPath`, `error`.
- **Surface:** derived from `transcriptPath` before it is dropped: `app` (`~/.gemini/antigravity/`), `cli` (`~/.gemini/antigravity-cli/`), `ide` (`~/.gemini/antigravity-ide/`), else `unknown`. Never assume IDE.
- **Quota reading:**
  - Command: `<agy> usage --json`, via `ProcessRunner`, timeout 15 s (`AppConstants.antigravityRequestTimeout`), output limit 256 KiB (`AppConstants.antigravityOutputLimit`).
  - Minimum version 1.5.22 (`AntigravityCLIKeys.minimumVersion`), read with `<agy> --version` once per located binary path and modification date.
  - Polling: every 60 s window visible, 300 s hidden, none while displays sleep, one read at once on display wake, one read in flight, failures back off ×2 up to 1800 s, clock set back clamps to `0...interval`. Same values and rules as Codex: shared schedule.
  - Never a model call, never a prompt, never `-p` with text.
- **Quota semantics:**
  - `usedPercent = (1 − remaining_fraction) × 100`. `remaining_fraction` accepts JSON integers and doubles in `0...1`; outside that range, or missing, the bucket is dropped. A bucket with only a count and no fraction is dropped (listed as partial).
  - `window`: `"weekly"` → weekly (10080 min). `"5h"` → five-hour (300 min), observed live (agy 1.5.26, 2026-12-10); `"five_hour"`, `"fiveHour"` → five-hour too: unverified spellings, Ruling P3-1. A `reset_time` before 2000-01-01 (Antigravity sends `"1970-01-01T00:00:00Z"` for a group never used) means the window has not started: 100 % remaining, "non ancora usata". Any other value is dropped.
  - A bucket without a parseable `reset_time` is dropped.
  - Groups keep the order of the response. The primary group is the first with at least one kept window; its windows fill `ProviderLimits.fiveHour` / `weekly`; all groups with kept windows go in `ProviderLimits.groups`.
  - `status` other than `"SUCCESS"`, or a missing `command.data.groups` array → `unsupportedFormat` → `.unsupportedVersion`, never zero. A decodable response with no kept window applies no reading and is not a failure (as Codex).
  - Never show an Antigravity group as Claude or Codex quota, even when named Claude or GPT.
- **Antigravity integration status:**

  | Situation | Status |
  |---|---|
  | `agy` not found | `.notInstalled` |
  | version below 1.5.22 | `.unsupportedVersion` |
  | undecodable envelope | `.unsupportedVersion` |
  | exit ≠ 0, timeout, output truncated | `.transientError(short)` |
  | reading applied, or decodable with nothing to show | `.ready` |

  Sign-in and API-key modes are not observable safely on this Mac: they fall under the transient row until a real sample exists (partial, README).
- **Copy (Italian, exact):**
  - source label `antigravityCLI`: "Quota account Antigravity tramite CLI";
  - `.notInstalled` (Antigravity): "CLI agy non trovata";
  - `.unsupportedVersion` (Antigravity): "Aggiorna agy alla 1.5.22 o successiva";
  - setup follow-up: "Antigravity: gli hook valgono per le conversazioni nuove.";
  - the phase-1 "Da configurare: installa la CLI agy" stays for `.needsSetup` only.
- **Approvals:** Antigravity permission waits stay undetected (`unavailable`, spec §7.5): no amber from silence or a pending tool. Only `ask_question` makes a question wait.
- **Dev standards:** constants in `Constants/`, types in `Types/`, errors in `Errors/`, no magic values, small files, pure rules in Core with tests, the app target has no tests.
- **Phase-1 and phase-2 rules still binding:** session states and colours, "Risposta pronta", precedence rules, "dati datati", R3/R4 card rules, R5 (reuse only a live connection), R6 (no `reason` field).
- **Safety for implementers:**
  - Never write `~/.gemini`, `~/.codex`, `~/.claude`, `~/Applications`, `/Applications`, `~/Library/LaunchAgents` or `~/Library/Application Support/EdgeDashboard`.
  - Never run the real `agy`, `codex` or `claude` in tests: a fake `agy` script prints fixtures.
  - Never run `scripts/install.sh` / `uninstall.sh`, `launchctl`, brew, the `dist/` app; never write any defaults domain.
  - Manual CLI runs set `EDGE_DASHBOARD_DATA_DIR`, `EDGE_DASHBOARD_CLAUDE_SETTINGS`, `EDGE_DASHBOARD_CODEX_HOOKS` and `EDGE_DASHBOARD_ANTIGRAVITY_HOOKS` to scratch paths.

## Review Focus

1. **`agy` hangs, prints non-JSON or floods stdout** → read ends at 15 s or 256 KiB, status transient, last reading kept and aged. Test `hungOrFloodingAgyIsTransientAndKeepsReading` (Task 2).
2. **`remaining_fraction` as `0`, `1`, `0.37`, `1.2`, `-0.1`, `"0.5"`** → the first three decode; the others drop the bucket, never 0 % or 100 % invented. Test `remainingFractionShapes` (Task 1).
3. **Account with a weekly limit only (the observed case) while the card is set to 5H** → the card shows the weekly window, not an empty ring. Test `cardFallsBackToTheWindowTheReadingHas` (Task 3).
4. **The relay must never block Antigravity tools** → `PreToolUse` prints `{"decision":"allow"}` and exits 0 with 2 MiB stdin, invalid JSON, an unknown event and an unwritable data dir. Test `preToolUseAlwaysAllowsAndExitsZero` (Task 4).
5. **A `hooks.json` with foreign entries, a user key that is not ours, a symlink, a non-object root** → foreign keys untouched, symlink kept, invalid file refused unchanged. Tests in Task 5.

---

### Task 1: Core — `agy usage --json` decoding, version check, model groups

**Files:**
- Create:
  - `Sources/DashboardCore/Types/AntigravityQuota.swift`: `AntigravityQuotaOutcome`, `AntigravityUsage`;
  - `Sources/DashboardCore/Parsing/AntigravityUsageDecoder.swift`;
  - `Sources/DashboardCore/Parsing/AntigravityVersion.swift` (parse and compare `MAJOR.MINOR.PATCH`);
  - `Sources/DashboardCore/Constants/AntigravityCLIKeys.swift` (JSON keys, `usage`/`--json`/`--version` arguments, window spellings, `minimumVersion`);
  - `Sources/DashboardCore/Errors/AntigravityCLIError.swift`;
  - `Tests/DashboardCoreTests/AntigravityUsageDecoderTests.swift`;
  - fixtures `Tests/DashboardCoreTests/Fixtures/antigravity/`: `VERSION` (`1.5.26`), `usage-1.5.26.json` (the captured response, verbatim), `usage-two-groups.json` (synthetic: group "Gemini Models" with weekly + `five_hour`, group "Claude and GPT Models" with weekly), `usage-error-status.json` (`status: "ERROR"`), `usage-no-groups.json` (`command.data: {}`).
- Modify:
  - `Types/Limits.swift`: `QuotaSource.antigravityCLI` (`isProviderFetch` true); `public struct QuotaGroupReading: Codable, Equatable, Sendable { name: String; fiveHour: LimitWindow?; weekly: LimitWindow? }`; `ProviderLimits.groups: [QuotaGroupReading]?` (optional, so saved rows still decode).

**Interfaces:**
- Produces:
  - `enum AntigravityUsageDecoder { static func limits(from data: Data, observedAt: Date) throws(AntigravityCLIError) -> ProviderLimits? }`: nil when decodable with no kept window.
  - `struct AntigravityVersion: Comparable { init?(_ text: String) }` — accepts `1.5.26` and `agy 1.5.26` / `antigravity 1.5.26\n`.
  - `public enum AntigravityQuotaOutcome: Equatable, Sendable { case binaryMissing, outdated(String), nothingToShow, limits(ProviderLimits), failure(AntigravityCLIError) }` with `var integrationStatus: IntegrationStatus` per the Global Constraints table.
  - `public enum AntigravityCLIError: Error, Equatable, Sendable { case unsupportedFormat(String), exited(Int32), timedOut, outputTooLarge, launchFailed(String) }`; `unsupportedFormat` → `.unsupportedVersion`, the rest → `.transientError`.

- [ ] **Step 1: Write the failing tests.**
  - `capturedResponseGivesWeeklyOnly`: `usage-1.5.26.json` → `weekly.usedPercent == 100`, `windowMinutes == 10080`, `resetsAt == 2026-12-14T08:57:32Z`, `fiveHour == nil`, `groups?.count == 1`, `source == .antigravityCLI`.
  - `twoGroupsKeepOrderAndPrimary`: `usage-two-groups.json` → primary windows from "Gemini Models", `groups` names in response order.
  - `remainingFractionShapes`: buckets with `0`, `1`, `0.37` → used 100, 0, 63; `1.2`, `-0.1`, `"0.5"`, absent → bucket dropped.
  - `unknownWindowAndMissingResetAreDropped`.
  - `countOnlyBucketIsDropped`: `{"remaining_count": 12}` without a fraction.
  - `errorStatusAndMissingGroupsAreUnsupportedFormat`.
  - `nothingToShowIsNil`: groups present, every bucket dropped → nil.
  - `versionParsingAndMinimum`: `1.5.26` ≥ `1.5.22`, `1.5.21` <, `1.10.0` > `1.9.9`, garbage → nil.
  - `outcomeIntegrationStatus`: the Global Constraints table, one assertion per row.
  - `savedLimitsWithoutGroupsStillDecode`: a phase-2 JSON row (no `groups`) decodes with `groups == nil`.
- [ ] **Step 2: Run** `swift test --filter AntigravityUsageDecoderTests`. Expected: FAIL (types missing).
- [ ] **Step 3: Implement.** Decode with `JSONSerialization` (tolerant, like the Codex decoder); unknown fields ignored; a non-object root or wrong-typed `groups` is `unsupportedFormat`.
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 5: Commit**: `feat(core): agy usage decoding, version check and model groups`.

---

### Task 2: Core — Antigravity quota service and the shared quota schedule

**Files:**
- Create:
  - `Sources/DashboardCore/Integration/AntigravityBinaryLocator.swift`: `AGY_BINARY` env, then `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`, `~/.local/bin/agy`; executable files only;
  - `Sources/DashboardCore/State/AntigravityQuotaService.swift`;
  - `Sources/DashboardCore/Types/ProviderQuotaService.swift`: the protocol;
  - `Tests/DashboardCoreTests/Fixtures/antigravity/fake-agy.sh` (`FAKE_AGY_MODE`: `ok`, `twoGroups`, `errorStatus`, `garbage`, `exit2`, `hang`, `flood`, `old` (prints version 1.5.21), `log` lines to `FAKE_AGY_LOG`);
  - `Tests/DashboardCoreTests/AntigravityQuotaServiceTests.swift`.
- Modify:
  - rename `State/CodexQuotaPollSchedule.swift` → `State/ProviderQuotaPollSchedule.swift` (`enum ProviderQuotaPollSchedule`, same signature and behaviour); rename the constants `codexQuotaVisibleInterval` / `codexQuotaHiddenInterval` → `providerQuotaVisibleInterval` / `providerQuotaHiddenInterval`; move and rename the tests to `ProviderQuotaPollScheduleTests`;
  - `CodexQuotaService`: conform to `ProviderQuotaService` (no behaviour change);
  - `AppConstants`: `antigravityRequestTimeout = 15`, `antigravityOutputLimit = 262_144`;
  - `DashboardEngine`: `applyAntigravityQuota(_:now:)`.

**Interfaces:**
- Consumes: `ProcessRunner.run(executable:arguments:timeout:outputLimit:)`, Task 1 decoder, version and outcome.
- Produces:
  - `public protocol ProviderQuotaService: Actor { func readNow() async; func suspend() async; func shutDown() async; var failures: Int { get } }`.
  - `public actor AntigravityQuotaService: ProviderQuotaService`:
    - `init(locate: @Sendable () -> URL?, run: @Sendable (URL, [String]) async -> ProcessResult = <ProcessRunner with the Global Constraints timeout and limit>, now: @Sendable () -> Date, apply: @Sendable (AntigravityQuotaOutcome) async -> Void)`;
    - `readNow()`: single flight (a call during a read joins it); locate → `.binaryMissing`; version check cached per path + modification date (`--version`), below minimum → `.outdated(version)`; then `usage --json`; timed out → `.failure(.timedOut)`, truncated → `.failure(.outputTooLarge)`, exit ≠ 0 → `.failure(.exited(status))`, else decode → `.limits` / `.nothingToShow` / `.failure(.unsupportedFormat)`;
    - `failures`: +1 per `.failure`, reset by `.limits` / `.nothingToShow`; `.binaryMissing` and `.outdated` neither count nor reset;
    - `suspend()` and `shutDown()`: no process outlives a read (`ProcessRunner` already kills the group); `shutDown()` makes later reads no-ops.
  - `DashboardEngine.applyAntigravityQuota(_ outcome: AntigravityQuotaOutcome, now: Date) throws -> DashboardState`: sets `reportedIntegrations[.antigravity]`; `.limits` → `storeLimits`; anything else stores nothing.

- [ ] **Step 1: Write the failing tests.**
  - `okReadAppliesAntigravityLimits`; `twoGroupsApplied`;
  - `missingBinaryReportsNotInstalled`; `oldVersionReportsUnsupportedVersionWithoutRunningUsage` (fake log has `--version` only);
  - `versionIsCheckedOncePerBinary` (two reads → one `--version` in the log);
  - `errorStatusAndGarbageAreUnsupportedVersion`;
  - `hungOrFloodingAgyIsTransientAndKeepsReading`: `hang` with a 1 s injected timeout → `.failure(.timedOut)`; `flood` → `.failure(.outputTooLarge)`; `failures == 2`; the engine still holds the first reading;
  - `concurrentReadsRunUsageOnce`;
  - `neverRunsAnythingButVersionAndUsage`: the fake log holds only `--version` and `usage --json`;
  - `shutDownStopsLaterReads`;
  - `ProviderQuotaPollScheduleTests`: the renamed Codex schedule tests, unchanged expectations.
  - Engine: `applyAntigravityQuotaStoresReadingAndStatus`.
- [ ] **Step 2: Run** the filtered tests. Expected: FAIL.
- [ ] **Step 3: Implement.** The fake script is called through the injected `locate`; tests never call the real locator's candidates.
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`; `pgrep -f fake-agy` empty. Expected: green.
- [ ] **Step 5: Commit**: `feat(core): Antigravity quota service and shared quota schedule`.

---

### Task 3: App + Core — generic quota poller, group rows, window fallback, copy

**Files:**
- Create:
  - `Sources/EdgeDashboard/Services/ProviderQuotaPoller.swift` (generic over `ProviderQuotaService`), replacing `CodexQuotaPoller.swift` (deleted);
  - `Sources/EdgeDashboard/Views/Console/QuotaGroupRows.swift`;
  - `Sources/DashboardCore/State/QuotaWindowChoice.swift`;
  - `Tests/DashboardCoreTests/QuotaWindowChoiceTests.swift`.
- Modify:
  - `AppController`: one `ProviderQuotaPoller` for Codex (behaviour unchanged, including quit awaiting `shutDown()`), one for Antigravity, both created, started, updated and stopped together;
  - `DashboardViewModel`: `applyAntigravityQuota(_:) async`;
  - `ProviderLimitDisplay` / its builder: `groups: [QuotaGroupDisplay]` (name + selected-window `LimitDisplay`, built with the same stale rules as the primary windows), empty for Claude and Codex;
  - `QuotaCard`: ring and secondary row use `QuotaWindowChoice`; then `QuotaGroupRows` for the groups after the primary; the source line;
  - `CopyConsole.swift` / `Copy.swift`: the Antigravity strings and source label from Global Constraints;
  - `PreviewData`: Antigravity with the captured weekly-only reading, and a two-group variant; render check.

**Interfaces:**
- Consumes: Task 2 protocol and service, Task 1 types.
- Produces:
  - `enum QuotaWindowChoice { static func shown(selected: LimitWindowKind, display: ProviderLimitDisplay) -> LimitWindowKind }`: the selected window when it has a reading (official, estimated or reset-since-observed); otherwise the other window when that one has a reading; otherwise the selected one. The saved preference never changes.
  - `@MainActor final class ProviderQuotaPoller<Service: ProviderQuotaService> { init(service:); start(presence:); update(_:); stop(); shutDown() async }`.

- [ ] **Step 1: Write the failing tests.**
  - `cardFallsBackToTheWindowTheReadingHas`: weekly-only display, selected `.fiveHour` → `.weekly`.
  - `selectedWindowWinsWhenItHasAReading`; `noReadingKeepsSelected`.
  - `groupsDisplayFollowStaleRules`: an old group reading shows `.estimated`.
  - `claudeAndCodexHaveNoGroups`.
- [ ] **Step 2: Run** the filtered tests. Expected: FAIL.
- [ ] **Step 3: Implement.** The poller is the current Codex poller made generic: same sleep/wake, presence and quit behaviour. Group rows: name in mono, one compact bar with the selected window's remaining share, at most `Theme.Quota.maxGroupRows` (3) rows on the Edge.
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`; then `EDGE_DASHBOARD_DATA_DIR=<scratch> .build/release/EdgeDashboard --render-preview <scratch>` and look at the Antigravity card in both variants. Expected: weekly ring shown, group rows readable.
- [ ] **Step 5: Commit**: `feat: Antigravity quotas on the console with model groups`.

---

### Task 4: Core + CLI — Antigravity hook relay, privacy filter and events

**Files:**
- Create:
  - `Sources/DashboardCore/Types/AntigravityHook.swift`: `AntigravityHookEvent` (raw values = the six PascalCase event names, `CaseIterable`), `AntigravitySurface`;
  - `Sources/DashboardCore/Integration/AntigravityPayloadFilter.swift`;
  - `Sources/DashboardCore/Constants/AntigravityHooksKeys.swift` (payload keys, tool names `ask_question`, `terminationReason` values, surface data-dir names, response bodies, `timeoutSeconds = 5`, hook entry name `edge-dashboard`);
  - `Tests/DashboardCoreTests/AntigravityHookTests.swift`;
  - fixture `Tests/DashboardCoreTests/Fixtures/antigravity/hook-stdin/` — one doc-derived stdin JSON per event plus `pre-tool-ask-question.json`, `stop-background.json` (`fullyIdle: false`), `stop-canceled.json` (`USER_CANCELED`), `stop-error.json` (`ERROR`); placeholder ids and paths only.
- Modify:
  - `HookInvocation`: `["hook","antigravity",<Event>]` → antigravity; `responseBody` per Global Constraints;
  - `Sources/edge-dashboard-hook/main.swift`: the response is written even when parsing, reading or recording fails;
  - `HookEventRecorder`: Antigravity payloads go through `AntigravityPayloadFilter` (nested `toolCall`, derived `surface`) instead of the flat kept-field list;
  - `HookEventParser`: the Antigravity mapping below; session id `antigravity:<conversationId>`; project from `cwd`, else the first `workspacePaths` entry;
  - `Types/Sessions.swift`: `SessionEvent.Kind.failed`; `SessionStateMachine`: `.failed` → `failed(since:)`.

**Interfaces:**
- Produces the mapping:

  | Antigravity event | `SessionEvent.Kind` |
  |---|---|
  | SessionStart | `.started` |
  | PreInvocation | `.promptSubmitted` |
  | PostInvocation | `.heartbeat` |
  | PreToolUse, `toolCall.name == "ask_question"` | `.notification(.question)` |
  | PreToolUse, other tools | `.toolStarted(name)` |
  | PostToolUse | `.toolStarted(name)` (the tool ran or the question was answered: working again) |
  | Stop, `terminationReason == "USER_CANCELED"` | `.interrupted` |
  | Stop, `terminationReason == "ERROR"` | `.failed` |
  | Stop, `fullyIdle == true` | `.stopped` |
  | Stop, `fullyIdle == false` | `.heartbeat` (work continues in the background) |

  A missing `conversationId` → nil. Unknown events → nil.
- `enum AntigravityPayloadFilter { static func filtered(_ payload: [String: Any]) -> [String: Any] }`.

- [ ] **Step 1: Write the failing tests.**
  - `invocationParsing`: `["hook","antigravity","PreToolUse"]` → antigravity; response bodies per event.
  - `antigravityMappingTable`: every fixture → its kind.
  - `payloadNeverKeepsPromptArgsOrPaths`: the recorded line for a stdin with `lastUserInput`, `toolCall.args`, `transcriptPath`, `artifactDirectoryPath`, `error` has none of them; `toolCall` keeps only `id`, `name`.
  - `surfaceFromTranscriptPath`: app, cli, ide, unknown (missing or foreign path).
  - `questionWaitsThenClears`: PreToolUse `ask_question` → `waiting(.question)`; PostToolUse same id → `working`.
  - `backgroundStopStaysWorking`, `canceledStopGoesIdle`, `errorStopFails`, `idleStopIsReady`.
  - `duplicateEventsAreIdempotent`: the same line twice → same state.
  - `firstEventWithoutSessionStartCreatesTheSession`.
  - CLI (`HookCommandTests`): `preToolUseAlwaysAllowsAndExitsZero` (2 MiB stdin, invalid JSON, unwritable data dir), `otherAntigravityEventsPrintEmptyJSON`, `antigravityLineHasProvider`.
- [ ] **Step 2: Run** `swift build` then the filtered tests. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 5: Commit**: `feat: Antigravity hook relay and event mapping`.

---

### Task 5: Core + CLI — Antigravity `hooks.json` installer, setup/teardown, uninstall, README

**Files:**
- Create:
  - `Sources/DashboardCore/Integration/AntigravityHooksPatcher.swift` (pure);
  - `Sources/DashboardCore/Integration/AntigravityHooksInstaller.swift` (`AgentIntegrationInstaller`, on `JSONConfigFile`);
  - `Tests/DashboardCoreTests/AntigravityHooksPatcherTests.swift`.
- Modify:
  - `SourcePaths`: `antigravityHooks` = `~/.gemini/config/hooks.json`, env override `EDGE_DASHBOARD_ANTIGRAVITY_HOOKS`, backup = path + `.edge-dashboard.bak`; `IngestionSandbox`;
  - `SetupCommand`: target `antigravity` (`--only claude|codex|antigravity`), order claude → codex → antigravity, follow-up copy from Global Constraints;
  - `SetupCopy`: the follow-up string;
  - `scripts/uninstall.sh`: `teardown --only antigravity` next to the Codex step, same error handling;
  - `scripts/common.sh` and the README overrides line: `EDGE_DASHBOARD_ANTIGRAVITY_HOOKS` (and the missing `EDGE_DASHBOARD_CODEX_HOOKS`);
  - `README.md`: "Configurare gli agenti" (Antigravity, the global file serves App, CLI and IDE), "Capacità" Antigravity row (quota from `agy usage --json` with groups; conversations from hooks; questions from `ask_question`; partial: approvals not detected, sign-in/API-key states not distinguished, count-only buckets and unknown windows not shown, CLI↔IDE quota pool not verified, no direct control), privacy section (what an Antigravity line keeps; `agy usage` contacts Google every 60 s visible / 300 s hidden), `Casks/edge-dashboard.rb` caveats if they list the configured files.
  - tests: `AgentIntegrationInstallerTests`, `HookCommandTests`.

**Interfaces:**
- Produces `enum AntigravityHooksPatcher`:
  - `install(into: [String: Any], hookBinary: String) -> [String: Any]`: sets the key `edge-dashboard` to `{"enabled": true, "SessionStart":[handler], "PreInvocation":[handler], "PostInvocation":[handler], "Stop":[handler], "PreToolUse":[{"matcher":"*","hooks":[handler]}], "PostToolUse":[{"matcher":"*","hooks":[handler]}]}`, one event per `AntigravityHookEvent` case; handler `{"type":"command","command": DashboardCommandLine.guarded(hookBinary:, arguments: ["hook","antigravity",<Event>]), "timeout": 5}`. The shape of the non-tool events is a constant the controller may switch after live validation.
  - `uninstall(from:) -> [String: Any]`: removes the key; `{}` → delete the file (symlink: keep the link, write `{}`).
  - A file whose root is not an object, or whose `edge-dashboard` value is not an object, is `invalidSettings` (refused, unchanged).

- [ ] **Step 1: Write the failing tests.**
  - `installAddsOurEntryWithSixEvents`; `installIsIdempotent`; `staleBinaryPathIsReplaced`;
  - `foreignEntriesAreUntouched`: an existing `{"my-lint":{"PreToolUse":[{"matcher":"run_command","hooks":[{"type":"command","command":"./lint.sh"}]}]}}` survives install and teardown byte-equal after normalization;
  - `uninstallRemovesOnlyOurKeyAndDeletesEmptyFile`;
  - `nonObjectRootOrEntryIsRefused`;
  - `HookCommandTests`: `setupDryRunShowsAntigravityDiffAndWritesNothing`, `setupOnlyAntigravityWithYesWritesHooksJSON`, `teardownOnlyAntigravityKeepsForeignEntries` (all with the four env overrides).
- [ ] **Step 2: Run** `swift build` then the filtered tests. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`; then `EDGE_DASHBOARD_ANTIGRAVITY_HOOKS=<scratch>/hooks.json … .build/debug/edge-dashboard-hook setup --only antigravity --dry-run` and check the diff creates the six events. `bash -n scripts/uninstall.sh`.
- [ ] **Step 5: Commit**: `feat: setup/teardown for Antigravity hooks.json`.

---

## Controller steps after Task 5 (not for implementers)

1. **Validate without touching Mauro's files:** write the generated `hooks.json` into a scratch `HOME/.gemini/config/` and ask the CLI to list loaded hooks there (`HOME=<scratch> agy -p "/hooks" --output-format json` if print mode handles `/hooks` without a turn, as it does for `/usage`; check `num_turns == 0`). Fix the non-tool event shape if the listing rejects it.
2. Run `setup --only antigravity --dry-run` from the installed binary; show Mauro the diff; apply only after his OK.
3. **Live capture with Mauro:** two Antigravity conversations in the app; one `ask_question`; one long `run_command`; one cancel. Compare the recorded lines with the doc-derived fixtures (keys, `surface: app`, `conversationId` stable per conversation), replace the fixtures with anonymised real ones, and fix the mapping if they differ.
4. Check the console: two rows, question amber then cleared, no amber during the long command, "Risposta pronta" at the end, the Antigravity card "Quota account Antigravity tramite CLI".
5. CPU: app and `agy` cost per poll at 60 s (expect ~0.3 s CPU per read).
