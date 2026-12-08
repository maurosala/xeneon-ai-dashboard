# Console agenti — Fase 1 (modello, Claude, UI) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Evolve the Edge dashboard into the console of the design's phase 1:
- a session model that keeps work state, liveness and freshness apart;
- Claude sessions taken from `claude agents --json --all`;
- quota cards labelled with source and freshness;
- a top bar above a 20/50/30 layout (quota cards, sessions, detail panel), with Statistiche moved into the detail panel;
- providers that can be hidden;
- a floating window mode;
- hybrid animations under 5% CPU.

**Architecture:**
- **DashboardCore (tested) gets:**
  - a `ProcessRunner`;
  - the Claude agents decoder and reconciler;
  - per-source quota readings;
  - the visibility and selection projections;
  - the new session states.
- **The app gets:**
  - a poller for `claude agents`;
  - the window modes;
  - the new views.
- **What stays:** the engine (`DashboardEngine` actor), SQLite, the ingestion pipeline, hooks and the HUD theme. They are extended, not replaced.

**Tech Stack:** Swift 6.4 with strict concurrency, SwiftUI with AppKit, Swift Testing, SQLite. No new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-08-multi-provider-console-design.md`. Read the section "Precisazioni dopo la lettura del costruttore" as well: it settles several phase-1 details. The original requirements file, `docs/superpowers/specs/2026-12-08-specifica-agenti-mac.md`, may not be in the repo yet. Where this plan and the design disagree, the design wins.

## Global Constraints

- **Italian UI copy**, all of it in `Sources/EdgeDashboard/Constants/Copy.swift`. Core strings go in Core `Constants/`.
- **Dev standards:**
  - constants in `Constants/`, types in `Types/`, no magic values;
  - small files;
  - logic out of views, and every rule that can be pure lives in Core with tests.
- **Session states shown, always as text as well as colour:**
  - `Al lavoro` (cyan);
  - `Attende risposta` and `Attende autorizzazione` (amber `#FF9A3C`, pulsing; the only warm colour);
  - `Risposta pronta` (green `#6DE3B1`; not counted as "aspettano te");
  - `Inattiva`;
  - `Errore` (coral `#FF6D7A`);
  - `Stato non aggiornato`.

  Liveness `noProcess` appears as a "processo terminato" tag inside the "Inattive e concluse" group.
- **Expiries:**

  | Rule | Value |
  |---|---|
  | "Risposta pronta" becomes Inattiva after | `AppConstants.finishedWaitExpiry` (2 h, unchanged) |
  | A `noProcess` session drops out after | 24 h (`AppConstants.deadSessionRetention`) |

- **`claude agents` polling:**
  - command: `claude agents --json --all`, using the absolute path of the `claude` binary;
  - interval: 2 s while the dashboard window is visible, 15 s while hidden;
  - suspended while the displays sleep; a read on wake;
  - timeout 5 s, output cap 1 MiB;
  - one read in flight at a time;
  - an error or timeout keeps the last list and marks it stale, never "zero sessions".
- **`claude agents` mapping:**

  | Field and value | Becomes |
  |---|---|
  | `status: busy` | working |
  | `status: waiting` + `waitingFor` = `permission prompt`, `sandbox request` or `worker request` | awaiting approval |
  | `status: waiting` + `waitingFor` = `input needed` or `dialog open` | awaiting answer |
  | `status: idle` | idle |
  | `state: working` | working |
  | `state: blocked` | awaiting approval |
  | `state: done` | ready |
  | `state: failed` | failed |
  | `state: stopped` | idle |
  | unknown value | `unknown` (shown as "Stato non aggiornato") |

  - A `pid` makes the session `processAlive(pid, startedAt)`.
  - A session missing from a valid output becomes `noProcess`.
  - Hook `session_id` = agents `sessionId`.
  - A session already waiting when first observed shows "rilevata in attesa da…".
- **Quotas:**
  - Every reading carries its `source`: `statusLine`, `anthropicAPI`, `codexRollout` or `unknown`.
  - Readings are stored per (provider, source) and never merged across sources.
  - The primary reading is the one with the most recent provider fetch. The Anthropic API counts as a provider fetch; status line and rollout are passive snapshots, ranked by `observedAt`. When the API is enabled and its last read succeeded it wins.
  - Divergence above 5 percentage points (`AppConstants.quotaDivergenceThreshold = 5`) shows "fonti divergenti".
  - The cards show the **remaining** percentage labelled "RESIDUO".
  - A window whose reset has passed shows "in attesa di aggiornamento" with no percentage.
  - Source labels:
    - "rilevata dalle sessioni" (status line, rollout);
    - "letta da Anthropic · endpoint non documentato" (API).
  - Freshness: "letta alle HH:mm" or "ultimo dato: ieri HH:mm / dd/MM HH:mm".
- **Antigravity** is a provider case in phase 1, visible by default. Its card reads "Da configurare: installa la CLI agy". It has no sessions.
- **Layout:**
  - **wide:** the three zones at 20/50/30 of the usable width, under a top bar;
  - **medium:** quotas | sessions, with the detail as a panel over the sessions, opened by tapping a row;
  - **narrow:** one column, with the detail full height and a back button.

  Every zone scrolls on its own, and nothing scrolls sideways. All measurements are logical points.
- **Detail selection:**
  - **follow** is the default: the most urgent request, else the most recent working session, else Statistiche;
  - **pinned:** a tap pins a session. Only "Segui automaticamente", or the session disappearing or being hidden, unpins it.
  - Updates never change a pinned selection.
- **Windows:**
  - `WindowMode` cases: `edge` (unchanged), `window` (shown as "Standard"; same saved raw value) and `floating` (`.floating` level, no focus stealing).
  - Floating is suspended while full screen and restored on exit.
  - "Su tutte le Scrivanie" is not implied by floating.
  - A window on a display that disappears is moved to an available display.
- **Provider visibility:**
  - Stored in UserDefaults under `visibleProviders`; default all three.
  - Hiding a provider filters cards, rows, counts, the ticker and the detail.
  - It never stops collection, deletes data or touches agents.
  - With zero providers visible: "Nessun provider selezionato" and an "Apri impostazioni" button.
- **Animations (hybrid):**
  - Static: background, grid, scan band and panels.
  - Continuous: ring rotation, the waiting pulse and the ticker only, each in its own local `TimelineView` at 20 fps.
  - Event transitions: 0.2 s.
  - The pause rules stay: occlusion, display sleep, Reduce Motion, Statiche.
  - Target: < 5% CPU for the app process with Live on, measured on a release build with at least one waiting row visible.
- **Accessibility:**
  - Reduce Transparency → opaque surfaces, keeping the user preference;
  - Increase Contrast → stronger borders and text;
  - Reduce Motion as today.
- **Settings window gains:**
  - provider toggles "Mostra Claude", "Mostra Codex" and "Mostra Antigravity";
  - an "Opacità piena" button;
  - the window mode picker "Edge / Standard / Flottante".
- **Safety:**
  - Never touch `~/.claude`, `~/.codex`, `~/.gemini`, `~/Applications`, `~/Library/LaunchAgents` or `~/Library/Application Support/EdgeDashboard`.
  - Never run `scripts/install.sh`, `scripts/uninstall.sh` or launchctl.
  - Never write the defaults domain `com.maurosala.edge-dashboard`.
  - Running `claude agents --json --all` is allowed: it is read-only.
  - Manual runs: `EDGE_DASHBOARD_DATA_DIR=<scratch>` with the debug or release binary. Before the run, set `readAnthropicLimits` to false in the `EdgeDashboard` domain. Afterwards, restore that domain exactly; it holds only the key `"NSWindow Frame EdgeDashboardWindow"`.
  - Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **A failing or slow `claude agents` must not empty the list.** On timeout, a non-zero exit or garbage JSON, the previous sessions stay, marked stale, and the top bar shows the degraded indicator. Pinned by `ClaudeAgentsReconcilerTests.errorKeepsLastListAsStale` and `ProcessRunnerTests.timeoutKillsAndReports` (Task 2).
2. **Selection stability.** A pinned session stays selected while rows reorder, appear or disappear. Hiding its provider unpins it explicitly; follow mode never jumps while pinned. Pinned by `DetailSelectionTests` (Task 4).
3. **Hidden providers are consistent everywhere:** cards, rows, the top-bar counts, the ticker and the detail. Pinned by `VisibleProjectionTests.hiddenProviderVanishesFromEveryCount` (Task 4).
4. **No invented quota values.** A missing window shows "Non disponibile"; a passed reset shows "in attesa di aggiornamento"; a corrupt reading never shows 0% or 100%; two sources are never summed. Pinned by `QuotaSelectionTests` (Task 3).
5. **CPU with waiting rows visible.** Live must stay under 5% on release. Measured by the controller after Task 8; Task 8 reports its own measurement.

---

### Task 1: Core — session model v2

**Files:**
- Modify `Sources/DashboardCore/Types/Provider.swift`: add `antigravity`.
- Modify `Sources/DashboardCore/Types/Sessions.swift`:
  - `WaitReason`: `permission`, `question`, `sandbox`, `dialog`. `finished` leaves the enum; old saved files are handled as described below.
  - `SessionState`: `waiting(WaitReason, since:)`, `working(since:)`, `ready(since:)`, `idle(since:)`, `failed(since:)`, `unknown(since:)`.
  - New `Liveness`: `processAlive(pid: Int32, startedAt: Date)`, `noProcess(since: Date)`, `unknown`.
  - New `SessionFreshness`: `fresh`, `stale(lastReceivedAt: Date)`.
  - `SessionSnapshot` gains:
    - `liveness: Liveness`;
    - `freshness: SessionFreshness`;
    - `name: String?`;
    - `cwd: String?`;
    - `waitObservedOnly: Bool` (true when it was first seen already waiting);
    - `pid: Int32?`.

    The new init parameters default, so existing call sites compile.
- Modify `Sources/DashboardCore/State/SessionStateMachine.swift`:
  - `Stop` → `ready`.
  - Expiry: `ready` → `idle` after `finishedWaitExpiry`.
  - Persistence: on decode, a stored `waiting(finished)` becomes `ready`. Use custom `Decodable` on `SessionState`/`WaitReason`, or a versioned wrapper on the machine file; your choice, tested.
- Modify `Sources/DashboardCore/Types/DashboardState.swift` and `State/DashboardStateBuilder.swift`:
  - `waitingCount` counts only `waiting` (blocked on the user);
  - add `readyCount`;
  - `workingCount` is unchanged.
  - Sort order: waiting by `since`, then ready, working, idle/failed/unknown.
- Every `switch` over `Provider`, `SessionState` or `WaitReason` in the app must compile. Give Antigravity placeholder colour, name and copy:
  - colour: green-cyan `#6DE3D0` in `Theme.Palette.antigravity`;
  - name: "Antigravity" in `Copy`.
- Test files:
  - `Tests/DashboardCoreTests/SessionStateMachineTests.swift` (extend);
  - `SessionStateDecodingTests.swift` (new);
  - `DashboardStateBuilderTests.swift` (extend).

**Interfaces:**
- Produces: `Provider.antigravity`, `SessionState.ready/failed/unknown`, `WaitReason.sandbox/dialog`, `Liveness`, `SessionFreshness`, the extended `SessionSnapshot` and `DashboardState.readyCount`.

- [ ] **Step 1: Write the failing tests.**
```swift
@Test func stopMakesSessionReadyNotWaiting()      // .stopped → .ready; waitingCount 0, readyCount 1
@Test func readyExpiresToIdleAfterTwoHours()
@Test func oldSavedFinishedWaitDecodesAsReady()    // JSON of the pre-change file with "finished" → .ready
@Test func sortOrderWaitingReadyWorkingIdle()
@Test func providerRawValuesUnchanged()            // "claude", "codex" still decode; "antigravity" new
```
- [ ] **Step 2:** Run `swift test --filter "SessionStateMachineTests|SessionStateDecodingTests|DashboardStateBuilderTests"`. Expected: FAIL.
- [ ] **Step 3:** Implement. Keep the app compiling with minimal view changes: map `ready` to the existing non-waiting row look, and leave the visuals to Task 7.
- [ ] **Step 4:** Run `swift build` (0 warnings) and `swift test`. Expected: all green.
- [ ] **Step 5:** Commit `feat(core): session model v2 — ready state, liveness, freshness, antigravity provider`.

---

### Task 2: Core — ProcessRunner and Claude agents source

**Files:**
- Create `Sources/DashboardCore/Integration/ProcessRunner.swift`:

  ```swift
  public struct ProcessResult: Sendable { status: Int32; stdout: Data; stderr: Data; timedOut: Bool; truncated: Bool }
  public enum ProcessRunner { static func run(executable: URL, arguments: [String], timeout: TimeInterval, outputLimit: Int) async -> ProcessResult }
  ```

  - Use `Process` with an explicit `executableURL` and argument array, no shell.
  - stdout and stderr are separate.
  - On timeout, terminate, then kill after `AppConstants.credentialReadKillGrace`.
  - Output past the limit is cut and flagged.
  - Reuse what you can from `ShellCommandRunner`; do not change its existing callers.
- Create `Sources/DashboardCore/Integration/ClaudeBinaryLocator.swift`. It resolves the `claude` executable, without PATH from a login shell:
  1. `CLAUDE_BINARY` env;
  2. `~/.local/bin/claude`;
  3. `/opt/homebrew/bin/claude`;
  4. `/usr/local/bin/claude`;
  5. otherwise `nil`, which means status `notInstalled`.

  Paths go in a Core constants file.
- Create `Sources/DashboardCore/Parsing/ClaudeAgentsDecoder.swift`. It decodes the JSON array tolerantly: unknown fields are ignored, and unknown `status`/`state`/`waitingFor` values become `.unknown`. Output: `[ClaudeAgentEntry]`, with the fields pid, cwd, kind, startedAt (ms → Date), sessionId, name, status, state, id and waitingFor. A non-array or unparseable input throws `ClaudeAgentsError.unsupportedFormat`.
- Create `Sources/DashboardCore/State/ClaudeAgentsReconciler.swift`. It is pure.
  - `reconcile(previous: [String: SessionSnapshot], entries: [ClaudeAgentEntry], now: Date) -> [String: SessionSnapshot]` applies the mapping table in the Global Constraints.
  - A session missing from a valid output becomes `noProcess(since: now)`.
  - `markStale(previous:, at:)` is used after an error.
  - Identity is `sessionId`, falling back to background `id`, then `pid + startedAt`.
- Create `Sources/DashboardCore/State/AgentsPollSchedule.swift`. It is a pure interval rule: `visible` 2 s, `hidden` 15 s, `asleep` none. The constants go in `AppConstants`.
- Modify `Sources/DashboardCore/State/DashboardEngine.swift`:
  - add `applyClaudeAgents(_ result: Result<[ClaudeAgentEntry], Error>, now:) -> DashboardState`;
  - the state merge: agents snapshots win on state and liveness; hook-derived sessions with the same `sessionId` lend `lastAction` and `project`;
  - Claude hook sessions absent from agents stay, with their hook state, as today;
  - persist the result as the machine is persisted today.
- Create `Sources/DashboardCore/Types/IntegrationStatus.swift`: `ready`, `needsSetup`, `loginRequired`, `unsupportedVersion`, `notInstalled`, `transientError(String)`, `disabled`. `DashboardState` gains `integrations: [Provider: IntegrationStatus]`; Antigravity is `.needsSetup`.
- Create the fixture `Tests/DashboardCoreTests/Fixtures/claude/agents-2.1.339.json`, anonymised (paths and names replaced) from a real `claude agents --json --all` run. Add synthetic cases for `waiting` + each `waitingFor`, for a background entry with `state` and `id`, and for an unknown status.
- Test files: `ProcessRunnerTests.swift`, `ClaudeAgentsDecoderTests.swift`, `ClaudeAgentsReconcilerTests.swift` and `AgentsPollScheduleTests.swift`.

**Interfaces:**
- Consumes Task 1 types.
- Produces:
  - `ProcessRunner.run`;
  - `ClaudeBinaryLocator.locate() -> URL?`;
  - `ClaudeAgentsDecoder.decode(_:)`;
  - `ClaudeAgentsReconciler`;
  - `AgentsPollSchedule.interval(visible:displaysAsleep:) -> TimeInterval?`;
  - `DashboardEngine.applyClaudeAgents(_:now:)`;
  - `IntegrationStatus` and `DashboardState.integrations`.

- [ ] **Step 1: Write the failing tests.**
```swift
@Test func decodesRealFixture()                         // 5 entries, sessionId/name/status/pid
@Test func unknownStatusIsUnknownNotError()
@Test func waitingForMapsToApprovalOrAnswer()           // permission prompt→approval, input needed→answer
@Test func missingFromValidOutputBecomesNoProcess()
@Test func errorKeepsLastListAsStale()                  // markStale: same sessions, freshness .stale
@Test func firstSeenWaitingIsMarkedObservedOnly()
@Test func pidReuseWithDifferentStartIsANewProcess()
@Test func timeoutKillsAndReports()                     // /bin/sleep 5 with timeout 0.2 → timedOut
@Test func outputLimitTruncates()
@Test func intervalsVisibleHiddenAsleep()               // 2, 15, nil
```
- [ ] **Step 2:** Run the focused tests. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 5:** Commit `feat(core): claude agents source — process runner, decoder, reconciler`.

---

### Task 3: Core — per-source quota readings

**Files:**
- Modify `Sources/DashboardCore/Types/Limits.swift`:
  - `ProviderLimits` gains `source: QuotaSource?`, optional in its Codable form so old rows decode as nil = `unknown`.
  - New `QuotaSource`: `statusLine`, `anthropicAPI`, `codexRollout`, `unknown`.
  - New `isProviderFetch: Bool`, true only for `anthropicAPI`.
- Modify `Sources/DashboardCore/Constants/UsageStoreSQL.swift` and `Storage/UsageStore.swift`:
  - new table `limit_readings(provider TEXT, source TEXT, json TEXT, observed_at REAL, PRIMARY KEY(provider, source))`;
  - `saveReading(_:)` and `readings(for:) -> [ProviderLimits]`.
  - The old `limits` table is read once as source `unknown` if `limit_readings` is empty for that provider; it is not dropped.
- Delete `LimitsMerger` and `saveMergingLimits`. Update every source to save its own reading with its source: status line, Codex rollout and the Anthropic poller via `DashboardEngine.storeLimits`.
- Create `Sources/DashboardCore/State/QuotaSelection.swift`. It is pure:
  - `primary(readings:apiEnabled:) -> ProviderLimits?` applies the rule in the Global Constraints;
  - `divergence(readings:) -> Bool` is true when any window differs by more than 5 points between two non-stale readings.
- Modify `Types/Limits.swift` `LimitDisplay`:
  - `official` and `estimated` keep `usedPercent`;
  - add `remainingPercent` (100 − used, clamped);
  - `resetSinceObserved` keeps its case; its copy becomes "in attesa di aggiornamento" in Task 6, and the ticker copy changes accordingly.
  - `ProviderLimitDisplay` gains `source: QuotaSource`, `observedAt: Date?` and `isDivergent: Bool`.
- Modify `Formatting/TelemetryLine.swift`: a passed reset prints `IN ATTESA` instead of `~0%`. The word goes in `TelemetryCopy`.
- Test files: `QuotaSelectionTests.swift` and `UsageStoreTests.swift` (extend), plus `TelemetryLineTests` (update).

**Interfaces:**
- Consumes Task 1 types.
- Produces:
  - `QuotaSource`;
  - `ProviderLimits.source`;
  - `UsageStore.saveReading` / `readings(for:)`;
  - `QuotaSelection`;
  - `ProviderLimitDisplay.source/observedAt/isDivergent`;
  - `LimitDisplay.remainingPercent`.

- [ ] **Step 1: Write the failing tests.**
```swift
@Test func apiReadingWinsWhenEnabled()
@Test func newestPassiveSnapshotWinsWithoutAPI()
@Test func sourcesAreNeverMerged()                      // statusLine has 5h only, API weekly only → primary API, 5h missing shows unavailable, not statusLine's
@Test func divergenceAboveFivePoints()                  // 40 vs 46 → true; 40 vs 44 → false
@Test func legacyLimitsRowReadAsUnknownSource()
@Test func passedResetIsAwaitingUpdateNotZero()
@Test func remainingIsHundredMinusUsedClamped()
@Test func tickerShowsInAttesaForPassedReset()
```
- [ ] **Step 2:** Run the focused tests. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 5:** Commit `feat(core): per-source quota readings, primary selection, divergence`.

---

### Task 4: Core — visibility, selection and window-mode rules

**Files:**
- Create `Sources/DashboardCore/Types/ConsolePreferences.swift`:
  - `visibleProviders: Set<Provider>`, default `Set(Provider.allCases)`;
  - `selectedLimit: [Provider: LimitWindowKind]` (`.fiveHour` / `.weekly`), default `.fiveHour`.
- Create `Sources/DashboardCore/Storage/ConsolePreferencesStorage.swift`. It mirrors `AppearanceSettingsStorage` (injected `UserDefaults`, keys in Core Constants). Unknown provider strings are ignored.
- Create `Sources/DashboardCore/State/VisibleProjection.swift`. `project(_ state: DashboardState, visible: Set<Provider>) -> DashboardState` filters limits, sessions, counts, `integrations` and `topProjectsToday`. `TelemetryLine` must then take the projected state.
- Create `Sources/DashboardCore/State/DetailSelection.swift`:
  - `enum DetailMode { case follow; case pinned(sessionID: String); case statistics }` (`statistics` = pinned to Statistiche from the top bar, left only by "Segui automaticamente" or a row tap);
  - `enum DetailContent { case session(SessionSnapshot); case statistics; case noProviders }`;
  - `resolve(mode:, state:) -> (content: DetailContent, mode: DetailMode)`:
    - **follow:** the most urgent waiting request (oldest `since`), else the most recent working session, else statistics;
    - **pinned:** the pinned session if present, else back to follow;
    - **no visible providers:** `noProviders`.
- Modify `Sources/DashboardCore/Types/Layout.swift`:
  - add `WindowMode.floating`, raw value `"floating"`;
  - `WindowMode.window` keeps its raw value.
  - Add `LayoutMode` doc updates for the new zones. The selection rule is unchanged.
- Test files: `VisibleProjectionTests.swift`, `DetailSelectionTests.swift`, `ConsolePreferencesStorageTests.swift` and `LayoutMetricsTests` (extend for `WindowMode` raw values).

**Interfaces:**
- Consumes Tasks 1–3.
- Produces:
  - `ConsolePreferences`;
  - `ConsolePreferencesStorage`;
  - `LimitWindowKind`;
  - `VisibleProjection.project`;
  - `DetailSelection.resolve`, `DetailMode` and `DetailContent`;
  - `WindowMode.floating`.

- [ ] **Step 1: Write the failing tests.**
```swift
@Test func hiddenProviderVanishesFromEveryCount()       // sessions, waiting/working/ready counts, limits, integrations, top projects
@Test func zeroVisibleGivesNoProviders()
@Test func followPicksOldestWaitingThenRecentWorkingThenStats()
@Test func pinnedSurvivesReorderAndNewRows()
@Test func pinnedOnHiddenProviderFallsBackToFollow()
@Test func pinnedSessionGoneFallsBackToFollow()
@Test func statisticsModeStaysUntilRowTapOrFollow()
@Test func preferencesDefaultAllVisibleAndRoundTrip()
@Test func windowModeRawValuesStable()                  // "edge", "window", "floating"
```
- [ ] **Step 2:** Run the focused tests. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 5:** Commit `feat(core): provider visibility, detail selection, floating window mode`.

---

### Task 5: App — services: agents poller, preferences, window modes

**Files:**
- Create `Sources/EdgeDashboard/Services/ClaudeAgentsPoller.swift`:
  - `@MainActor`;
  - drives `ProcessRunner` with `ClaudeBinaryLocator`;
  - timing from `AgentsPollSchedule`, fed by `AnimationGate`'s visibility and sleep inputs (reuse them; do not add observers twice);
  - one read in flight at a time;
  - results go to `DashboardViewModel` → `engine.applyClaudeAgents`;
  - a read on wake.
  - The Claude integration status becomes `notInstalled` when the binary is missing, `transientError` after a failure, and `ready` otherwise.
- Create `Sources/EdgeDashboard/Services/ConsolePreferencesStore.swift`: `@Observable`, wrapping the Core storage, live.
- Modify `Sources/EdgeDashboard/Services/DashboardViewModel.swift`:
  - expose `visibleState` (projected);
  - `detail` resolved through `DetailSelection`;
  - `pin(_:)` and `followAutomatically()`.
- Modify `Sources/EdgeDashboard/Services/EdgeWindowController.swift` and `FullScreenTracker.swift`:
  - add `placeAsFloating()`: `.floating` level, `.fullScreenPrimary`, no `.canJoinAllSpaces`, never `makeKey` on data updates;
  - entering full screen from floating drops to `.normal` and restores `.floating` on exit;
  - add a display-removal check (`NSApplication.didChangeScreenParametersNotification`) that moves an off-screen Standard or Floating window onto the main screen. Edge mode keeps its existing fallback logic.
- Modify `Sources/EdgeDashboard/Views/MenuBarContent.swift` and `SettingsView.swift`:
  - menu mode items "Edge", "Standard" and "Flottante";
  - settings: a "Finestra" picker with the same three, the three "Mostra …" toggles, and an "Opacità piena" button that sets the opacity to 100%.
  - All copy goes in `Copy`.
- Modify `Sources/EdgeDashboard/Services/AppController.swift`: wire the poller, the store and the mode changes; stop the poller in `stop()`.
- Accessibility:
  - observe `NSWorkspace.accessibilityDisplayOptionsDidChangeNotification` (already observed by `AnimationGate`; share it);
  - with Reduce Transparency, apply solid appearance without changing the stored setting;
  - expose `increaseContrast` to views via the environment.

**Interfaces:**
- Consumes Tasks 1–4.
- Produces:
  - `ClaudeAgentsPoller`;
  - `ConsolePreferencesStore`;
  - `DashboardViewModel.visibleState/detail/pin/followAutomatically`;
  - window `.floating`;
  - `@Environment` values `reduceTransparency` / `increaseContrast` (or the SwiftUI built-ins, if they cover it; say which).

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** Run `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 3: Manual check, using the Safety run recipe.**
  - Launch the debug app in Standard mode and confirm Claude sessions appear from `claude agents` within about 3 s. Use a temporary stderr log, removed before commit.
  - Switch to Flottante and confirm the window level is `.floating`.
  - Enter and exit full screen and confirm floating is restored.
  - Rename the claude binary path through `CLAUDE_BINARY=/nonexistent` and confirm the status is `notInstalled` and the list is not emptied.
  - Report what you could and could not verify.
- [ ] **Step 4:** Commit `feat(app): claude agents poller, provider visibility, floating window`.

---

### Task 6: App — top bar and quota zone

**Files:**
- Create `Sources/EdgeDashboard/Views/Console/TopBar.swift`:
  - Mac name from `Host.current().localizedName`, uppercased;
  - "◆ N AL LAVORO" and "◆ N ASPETTANO TE" (amber), both from the projected state;
  - the degraded indicator "⚠ <PROVIDER> DATI DATATI" when any visible integration is `transientError` or any primary reading is stale;
  - buttons STATISTICHE (sets `DetailMode.statistics`), ⚙ (settings) and a window-mode menu.
- Create `Sources/EdgeDashboard/Views/Console/QuotaCard.swift` and `QuotaZone.swift`. One compact card per visible provider:
  - name in DIN;
  - a small ring on the selected window showing **RESIDUO NN%**, where the number is bigger than the ring decoration;
  - the other window as a segmented-bar row;
  - reset time;
  - a mono source + freshness line using the copy from the Global Constraints;
  - a "fonti divergenti" tag;
  - "Non disponibile" / "—" for a missing window;
  - "in attesa di aggiornamento" for a passed reset.

  The Antigravity card shows the needs-setup text. Tapping a card's secondary row switches the selected window, persisted in `ConsolePreferences.selectedLimit`.
- Reuse `HUDRing`, `SegmentedBar` and `GlassPanel`. Delete `LimitsColumn.swift` and `LimitGauge.swift` if nothing else uses them.
- Copy goes in `Copy.swift`; sizes go in `Theme`/`ThemeColumns`.

**Interfaces:**
- Consumes Task 5's `visibleState`, `ConsolePreferencesStore` and the window controls.
- Produces `TopBar` and `QuotaZone`.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** Run `swift build` (0 warnings) and `swift test`.
- [ ] **Step 3:** Extend `PreviewData` with:
  - Antigravity needs-setup;
  - a divergent Claude;
  - a passed reset for Codex;
  - a stale integration.

  Render `--render-preview` and check the 2560×720 image. Full layout assembly happens in Task 7; until then, a temporary host view in the preview is fine if it is removed in Task 7.
- [ ] **Step 4:** Commit `feat(app): console top bar and quota cards with source and freshness`.

---

### Task 7: App — sessions zone, detail panel, layouts

**Files:**
- Create `Sources/EdgeDashboard/Views/Console/SessionsZone.swift` and `SessionLine.swift`:
  - rows: diamond + provider tag + project/name + state text (one of the Global Constraints states, coloured) + last action + time in state ("rilevata in attesa da…" when `waitObservedOnly`);
  - waiting rows pulse amber;
  - ready rows are green and static;
  - a "processo terminato" tag for `noProcess`;
  - order: requests, then ready, working, then a collapsible "Inattive e concluse (N)" group (collapsed by default, persisted in `@AppStorage`);
  - the pinned row is highlighted;
  - stable `id` (`SessionSnapshot.id`);
  - the zone scrolls when it overflows.
- Create `Sources/EdgeDashboard/Views/Console/DetailPanel.swift`, `RequestDetail.swift` and `StatisticsDetail.swift`:
  - **request:** project, agent, reason, the text or command if the hook gave one (`lastAction`), otherwise "Il contenuto è disponibile nell'app di origine"; time waiting;
  - **working:** last action, cwd, pid, start;
  - **statistics:** the existing 14-day `TokenChart` + top projects, without the sweep;
  - **noProviders:** the empty state with "Apri impostazioni".
  - Header: "In evidenza: segue la richiesta più urgente" in follow mode, or a "Segui automaticamente" button when pinned.
  - **"Apri nell'app"**, only when a `pid` is known: walk the parent processes with `ProcessAncestry.hostApplication(for:)` (new, pure Core logic over a `ppid` lookup function, tested with a fake table; app side uses `sysctl`/`proc_pidinfo`). Find the first ancestor that is an `NSRunningApplication` with a bundle id, then activate it. Without a pid or host app, no button.
  - No approve or answer controls.
- Modify `Sources/EdgeDashboard/Views/DashboardLayouts.swift` and `DashboardView.swift`:
  - **wide:** `TopBar` above `QuotaZone | SessionsZone | DetailPanel` at 20/50/30 of the width after paddings and gaps;
  - **medium:** `TopBar` above `QuotaZone | SessionsZone`; `DetailPanel` slides over the sessions zone when a row is tapped or STATISTICHE is pressed, with a close button;
  - **narrow:** a single column (top bar, quota cards in a row or grid, sessions); the detail is full height with "‹ Sessioni".
  - The ticker stays at the bottom in wide and medium. `StatsColumn.swift`, `SessionsColumn.swift` and `SessionRow.swift` are deleted or folded in once unused.
- Create `Tests/DashboardCoreTests/ProcessAncestryTests.swift`.
- Regenerate `docs/screenshots/*.jpg` (1×, JPEG as today) with preview data covering:
  - a waiting request;
  - a ready session;
  - a stale integration;
  - Antigravity needs-setup;
  - a noProcess session.

  Add a `-detail-request` variant at 2560×720 showing the detail of a request.

**Interfaces:**
- Consumes Tasks 4–6.
- Produces the full console UI.

- [ ] **Step 1:** Write the failing `ProcessAncestryTests`: `walksToFirstAppAncestor`, `stopsAtLaunchd` and `cycleSafe`.
- [ ] **Step 2:** Implement.
- [ ] **Step 3:** Run `swift build` (0 warnings) and `swift test`.
- [ ] **Step 4:** Render the previews at all sizes; check for no clipping and readable text. Note differences from the design sketch in the report.
- [ ] **Step 5:** Commit `feat(app): sessions zone, detail panel and three-zone layouts`.

---

### Task 8: App — hybrid animations, CPU, README

**Files:**
- Modify `Sources/EdgeDashboard/Views/HUD/HUDClock.swift`, `HUDBackground.swift`, `PhaseEffects.swift`, `TelemetryTicker.swift` and `HUDRing.swift`:
  - remove the root `TimelineView` and the `\.hudPhase` environment flow;
  - each animated element (ring rotation layers, waiting pulse, ticker) owns a local `TimelineView(.animation(minimumInterval: 1/20, paused:))`, reading an `isAnimating` value from the environment (set once by `DashboardScreen` from `AnimationGate`);
  - the background grid and scan band become static, with no drift and a fixed band position;
  - the preview still renders at rest, plus the existing pulse frame.
  - `HUDPhase` stays the pure phase math; it is computed locally from `context.date`.
- Event transitions:
  - `.animation(.easeOut(duration: 0.2), value:)` on row state changes, the ring value, request arrival (a one-shot glow on the new row) and the detail content change;
  - nothing animates on the 5 s clock tick unless a value changed.
- README: update the screenshots section, Aspetto, the window modes and the providers list, and add a "Capacità (fase 1)" table:
  - Claude: sessions and quota ready;
  - Codex: sessions from rollout and hooks, quota from rollout, app server pending;
  - Antigravity: to be configured.

**Interfaces:**
- Consumes everything above.
- Produces the final phase-1 app.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** Run `swift build` (0 warnings) and `swift test`. Regenerate the screenshots if the at-rest frame changed.
- [ ] **Step 3: Measure CPU.**
  - Build with `swift build -c release`.
  - Run with the Safety recipe in Standard mode, the window visible and unoccluded (confirm with a temporary stderr log of `isAnimating`, removed before commit), and data containing at least one waiting row (a scratch data dir with a crafted `hook-events.jsonl` permission notification).
  - Sample with `top -l 12 -s 5 -pid <PID> -stats pid,cpu`, for Live and for Statiche.
  - Report the numbers.
  - If Live is ≥ 5%, profile with `sample <PID> 3` and reduce the cost by lowering only the ring rotation to 10 fps (a constant), then report again. Do not remove the pulse.
- [ ] **Step 4:** Commit `perf(app): local animation clocks, static background, event transitions; docs`.
