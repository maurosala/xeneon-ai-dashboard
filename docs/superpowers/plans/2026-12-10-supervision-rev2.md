# Supervision Console rev2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the detail panel into a supervisor that follows the most relevant session (AUTO) or the one the user picked (MANUAL). Add P0–P5 priority rules, an Activity Stream, a ticker that logs events, a richer detail panel and a "Supervision" preference.

**Architecture:** All rules live in `DashboardCore` as pure, tested types:
- `SupervisionPriority`
- an extended `DetailSelection`
- `RequestAttention`
- `ActivityLog`
- `ActivityTickerLine`

The engine feeds the activity log from ingested events, the `claude agents` merge and a one-time tail replay at launch. The SwiftUI app only wires and draws. It has no tests, by project design.

**Tech Stack:** Swift 6.4 (strict concurrency), SwiftPM, Swift Testing, SwiftUI/AppKit, SQLite (existing `UsageStore`), no dependencies.

**Spec:** `docs/superpowers/specs/2026-12-10-supervision-rev2-design.md`, approved by Mauro, based on `2026-12-10-supervision-rev2-input.md`.

## Global Constraints

- **Branch:** `feat/console-phase3`, already checked out. Commit there. Every commit message ends with a blank line, then `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **UI copy:** English only. Uppercase where the view uppercases. Provider names stay as they are: Claude, Codex, Antigravity. README and docs prose stay Italian and quote the English labels.
- **Copy locations:** user-facing strings go in the copy files:
  - App: `Sources/EdgeDashboard/Constants/Copy.swift`, `CopyConsole.swift`
  - Core: `Sources/DashboardCore/Constants/*Copy.swift`
  - Numbers and durations go in `AppConstants` (Core) or `Theme*` (App).
- **Labels (exact):**

  | Element | Label |
  |---|---|
  | AUTO indicator | `AUTO · SUPERVISING` |
  | MANUAL button | `SHOW MOST URGENT` |
  | Top bar | `N WORKING`, `N NEEDS YOU`, `N READY` |
  | Detail request state line prefix | `NEEDS YOU` |
  | Detail buttons | `OPEN SESSION` (replaces "Open in app"), `READ ANSWER` |
  | Detail sections | `TECHNICAL`, `RECENT ACTIVITY` |
  | Summary title | `SYSTEM OPERATIONAL` |
  | Summary, no integration issue | `All sources connected` |
  | Settings section | `Supervision` |
  | Settings toggle | `Follow the most urgent session automatically` |
  | Activity sources | `HOOKS`, `CLAUDE AGENTS` |
  | New sessions group | `ERRORS` |

- **Values:**
  - `AppConstants.readyPriorityWindow` = 600 s. It is used by P2 (ready) and P1 (failed).
  - `AppConstants.activityLogCapacity` = 200.
  - `AppConstants.activityReplayBytes` = 524_288.
  - `AppConstants.tickerEventCount` = 10.
  - `AppConstants.detailRecentEventCount` = 5.
- **Privacy:** activity events carry only provider, session key, project, state kind, tool name, `StopFailureKind`, time and source. They never carry request text, prompts, messages or answers. Nothing new is written to disk: the activity log lives in memory only. Reading the response preview is out of scope.
- **Preserve:** Appearance (opacity, 60% floor without blur, blur, Live/Static), Window modes (Edge, Standard, Floating), "Show …" toggles, Anthropic Limits toggle, `NSWindow.Level` and display handling. Do not change them.
- **Animations:** with Static or Reduce Motion there is no pulsing and the ticker stays still. Highlights stay visible as static border and colour (`AnimationPolicy` decides). No behaviour may depend on an animation.
- **Safety:**
  - Never touch `~/.claude`, `~/.codex`, `~/.gemini`, `~/Applications`, `/Applications`, `~/Library/LaunchAgents`, `~/Library/Application Support/EdgeDashboard`, or any defaults domain.
  - Never run `install.sh`, `uninstall.sh`, launchctl, brew, the `dist/` app, or real claude/codex/agy.
  - Tests use sandboxes: `IngestionSandbox`, `ShortTempDirectory`.
  - Renders run `EDGE_DASHBOARD_DATA_DIR=/private/tmp/claude-501/s/827224172254/scratchpad/<dir> .build/release/EdgeDashboard --render-preview /private/tmp/claude-501/s/827224172254/scratchpad/<out>`.
  - No subagents.
- **Verification per task:** `swift build` with 0 warnings, the task's tests, then one full `swift test`. App tasks also run `swift build -c release` and a render at 2560×720 and 1280×360, which the implementer checks by eye.

## Review Focus

1. **A session whose `since` keeps moving.** A working session whose tool changes every second must not make AUTO switch or the list reorder. Pinned by `toolChangeNeverSwitches` (Task 1) and `sameToolRepeatedLogsOnce` (Task 3).
2. **Clock crossing the 10-minute window while nothing changes.** A ready answer must drop below a working session in AUTO at 600 s even with no new event. The rebuild clock tick drives it. Pinned by `readyLosesToWorkingAfterWindow` (Task 1).
3. **Hidden provider.** Its requests must not count as unseen, must not appear in the stream or the ticker, and must not be picked by `SHOW MOST URGENT`. Pinned by `hiddenProviderNeverUnseen` (Task 2) and `hiddenProviderActivityProjected` (Task 3).
4. **Launch with a corrupt, rotated or huge hook log.** The replay must read at most 512 KB, skip bad lines and never block or fail the first rebuild. Pinned by `replayReadsTailOnlyAndSkipsBadLines` (Task 3).
5. **Supervision preference off.** The app starts on the summary. The button pins without enabling AUTO. A vanished pin returns to the summary, not to AUTO. Pinned by `preferenceOffNeverEnablesAuto` (Task 2).

---

### Task 1: Priority rules and the errors group (Core)

**Files:**
- Create: `Sources/DashboardCore/State/SupervisionPriority.swift`
- Modify: `Sources/DashboardCore/State/SessionConsoleRules.swift`, `SessionGroups.make`
- Modify: `Sources/DashboardCore/Types/SessionConsole.swift`, adding `errors` to `SessionGroups`
- Modify: `Sources/DashboardCore/Constants/AppConstants.swift`
- Test: `Tests/DashboardCoreTests/SupervisionPriorityTests.swift`, `SessionConsoleRulesTests.swift`

**Interfaces:**
- Produces:
  - `public enum PriorityLevel: Int, Comparable, Sendable { case request = 0, error, ready, working, inactive, ended }` (P0–P5).
  - `public enum SupervisionPriority`, with:
    - `static func level(of: SessionSnapshot, now: Date) -> PriorityLevel`
    - `static func candidate(in sessions: [SessionSnapshot], shown: SessionSnapshot.ID?, now: Date) -> SessionSnapshot?`. Returns `nil` when nothing is P0–P3.
    - `static func mostUrgent(in: [SessionSnapshot], now: Date) -> SessionSnapshot?`. Returns the oldest P0, else the oldest P1, else `candidate(in:shown:nil,now:)`.
  - `SessionGroups.errors: [SessionSnapshot]`, placed between `requests` and `ready`.
  - `SessionGroups.make(_:now:)`. It replaces `make(_:)`, and all callers are updated.

- [ ] **Step 1: Write the failing tests** in `SupervisionPriorityTests` using `ConsoleFixtures`.
  - **Level rules:**
    - `waitingIsRequest`: any `waiting` → `.request`.
    - `recentFailureIsError`: `failed(since: now-599)` → `.error`; `failed(since: now-601)` → `.inactive`.
    - `readyWithinWindowIsReady`: `ready(since: now-599)` → `.ready`; `ready(since: now-601)` → `.inactive`.
    - `endedProcessIsEnded`: `liveness: .noProcess` → `.ended` for any state.
    - `unknownStaysInactive`: `unknown` → `.inactive`.
  - **Candidate choice:**
    - `requestOldestFirst` (test A and P): two waits, the older is picked; after it resolves, the other is picked.
    - `codexApprovalBeatsClaudeWorking` (test A).
    - `readyLosesToWorkingAfterWindow`: ready 9 min ago plus working → ready; at `now + 2 min` → working.
    - `readyMostRecentFirst`: two ready answers, the more recent is picked.
    - `workingStaysOnShown`: two working, `shown` = the older → the older. With `shown: nil` → the more recent.
    - `toolChangeNeverSwitches`: same sessions with a different `lastAction` → same candidate.
    - `errorStaysOnShown`: two errors, `shown` = the newer → the newer.
    - `nothingActiveGivesNil`: only idle or ended sessions → `nil`.
    - `mostUrgentPrefersRequestsAndErrors`: request plus ready → the request; error plus working → the error; only working → the working one.
  - **Groups:** in `SessionConsoleRulesTests`, `recentFailureGoesToErrorsGroup`: a recent failure goes to `errors` and an old one goes to `inactive`. `inactiveCounts` counts only the failures that stayed in `inactive`.

- [ ] **Step 2: Run** `swift test --filter "SupervisionPriority|SessionConsoleRules"`. Expected: they fail to compile.

- [ ] **Step 3: Implement.**
  - `level` follows the design table in §1.
  - `candidate`:
    1. Take the best non-empty level among P0–P3.
    2. **P0:** always the oldest `since`.
    3. **P1/P2/P3:** `shown` if it is in that level. Otherwise P1 takes the oldest, P2 the most recent and P3 the most recent.
    4. Ties are broken by `id`.
  - `SessionGroups.make(_:now:)`:
    - `requests` = P0;
    - `errors` = P1;
    - `ready` = every `ready` that is not ended. The list keeps old ready answers: only AUTO drops them.
    - `working` stays as it is;
    - `inactive` = everything else.
  - Update `headerCounts` to add `SessionCount(.failed, errors.count)` when it is non-zero, after the request count.

- [ ] **Step 4: Run** the filtered tests, then the full `swift test`. Fix the callers of `make(_:)`.

- [ ] **Step 5: Commit** with message `feat(core): supervision priority levels and an errors group`.

### Task 2: AUTO / MANUAL supervision state (Core)

**Files:**
- Modify: `Sources/DashboardCore/State/DetailSelection.swift`
- Modify: `Sources/DashboardCore/Types/SessionConsole.swift` (`DetailHeader`)
- Create: `Sources/DashboardCore/State/RequestAttention.swift`
- Modify: `Sources/DashboardCore/Types/ConsolePreferences.swift`, `Constants/ConsolePreferencesKeys.swift`, `Storage/ConsolePreferencesStorage.swift`
- Test: `DetailSelectionTests.swift`, `Tests/DashboardCoreTests/RequestAttentionTests.swift`, `ConsolePreferencesStorageTests.swift`

**Interfaces:**
- Consumes (Task 1): `SupervisionPriority.candidate`, `mostUrgent`.
- Produces:
  - **`DetailMode`:** gains `case overview`, which is MANUAL with nothing picked. `.follow` = AUTO; `.pinned` and `.overview` = MANUAL.
  - **`DetailContent`:** gains `case overview`, and `DetailContentKind` gains `.overview`. AUTO with no candidate now gives `.overview`, not `.statistics`.
  - **`DetailSelection.resolve`:** becomes `resolve(mode:state:visible:shown:now:supervisionEnabled:) -> (content: DetailContent, mode: DetailMode)`.
    - `shown` is the session ID on screen now, used for stickiness.
    - A vanished pin returns `.follow` when supervision is enabled, else `.overview`.
  - **`DetailSelection.initialMode(supervisionEnabled: Bool) -> DetailMode`:** `.follow` or `.overview`.
  - **`DetailSelection.afterShowMostUrgent(state:visible:now:supervisionEnabled:) -> DetailMode`:**
    - when enabled: `.follow`;
    - otherwise: `.pinned(mostUrgent.id)`, or `.overview` when there is nothing.
  - **`DetailHeader`** becomes `.auto`, `.manual(isAlerting: Bool)` and `.hidden`. `.hidden` is for statistics and no providers.
    - `static func make(mode: DetailMode, hasProviders: Bool, isAlerting: Bool) -> DetailHeader`.
  - **`RequestAttention`** (`public struct RequestAttention: Equatable, Sendable`):
    - `var lastChoiceAt: Date`;
    - `mutating func userChose(at: Date)`;
    - `func unseen(in sessions: [SessionSnapshot], shown: SessionSnapshot.ID?, now: Date) -> Set<SessionSnapshot.ID>`. It returns the P0 sessions with `state.since > lastChoiceAt` and `id != shown`.
  - **`ConsolePreferences.supervisionEnabled: Bool`**, default `true`, under key `ConsolePreferencesKeys.supervisionEnabled = "supervisionEnabled"`.

- [ ] **Step 1: Write the failing tests.**
  - **`DetailSelectionTests`:**
    - `autoFollowsCandidate`: covers test A.
    - `manualKeepsPinnedWhenRequestArrives`: covers test B. The mode and content stay pinned.
    - `showMostUrgentReturnsToAuto`: covers test C, with `supervisionEnabled: true` → `.follow`.
    - `preferenceOffNeverEnablesAuto`, checked in four steps:
      1. `initialMode(false)` is `.overview`;
      2. `afterShowMostUrgent` with a request gives `.pinned(requestID)`;
      3. a vanished pin gives `.overview`;
      4. with no candidate it gives `.overview`.
    - `autoWithoutCandidateShowsOverview`.
    - `statisticsUnchanged`: the existing statistics behaviour still passes.
    - `secondTapStillUnpins`: the existing `mode(afterTapping:)` tests still pass.
    - `headerAutoAndManual`:
      - `make(.follow, true, false)` = `.auto`;
      - `make(.pinned, true, true)` = `.manual(isAlerting: true)`;
      - `make(.overview, true, false)` = `.manual(false)`;
      - `make(.statistics, …)` = `.hidden`.
  - **`RequestAttentionTests`:**
    - `requestBeforeChoiceIsNotUnseen`;
    - `requestAfterChoiceIsUnseen`;
    - `shownRequestIsNotUnseen`;
    - `resolvedRequestDropsOut`;
    - `choiceClearsUnseen`;
    - `hiddenProviderNeverUnseen`: the caller passes projected sessions, so a hidden provider's request is absent; the test asserts on the projected input.
  - **`ConsolePreferencesStorageTests`:** `supervisionDefaultsOnAndRoundTrips`.

- [ ] **Step 2: Run** `swift test --filter "DetailSelection|RequestAttention|ConsolePreferencesStorage"`. It should fail.

- [ ] **Step 3: Implement.** In `.follow`, `resolve` uses `SupervisionPriority.candidate(in: state.sessions, shown: shown, now: now)`. Keep `mode(afterTapping:)` unchanged.

- [ ] **Step 4: Run** the filtered tests, then the full `swift test`. Fix the callers of the old `resolve`; `DashboardViewModel` gets temporary defaults until Task 5.

- [ ] **Step 5: Commit** with the message `feat(core): AUTO/MANUAL supervision, overview and unseen requests`.

### Task 3: Activity log, engine feed and launch replay (Core)

**Files:**
- Create: `Sources/DashboardCore/Types/Activity.swift` (`ActivityEvent`, `ActivityKind`, `ActivityAttention`, `ActivitySource`)
- Create: `Sources/DashboardCore/State/ActivityLog.swift`
- Create: `Sources/DashboardCore/State/ActivityReplay.swift`
- Modify: `DashboardEngine.swift`, `DashboardState.swift` (`activity`), `VisibleProjection.swift`, `AppConstants.swift`, `TelemetryCopy.swift` or a new `ActivityCopy.swift` (Core strings)
- Test: `Tests/DashboardCoreTests/ActivityLogTests.swift`, `ActivityReplayTests.swift`, `DashboardEngineTests.swift`

**Interfaces:**
- Produces:
  - **`ActivityKind`:** `needsApproval(WaitReason)`, `needsAnswer(WaitReason)`, `answerReady`, `startedWorking`, `toolChanged(String)`, `failed(StopFailureKind?)`, `idle`, `ended`.
  - **`ActivityAttention`:** `high` for request kinds and `failed`, `medium` for `answerReady` and `startedWorking`, `low` for everything else.
  - **`ActivitySource`:** `.hooks`, `.claudeAgents`.
  - **`ActivityEvent`:** `Equatable, Sendable, Identifiable`. Fields: `at: Date`, `provider`, `sessionKey: SessionSnapshot.ID`, `project: String`, `kind`, `attention`, `source`. `isPrimary` is false only for `toolChanged`.
  - **`ActivityLog`:** `public struct ActivityLog: Equatable, Sendable`.
    - `mutating func record(before: SessionSnapshot?, after: SessionSnapshot?, at: Date, source: ActivitySource)` derives 0, 1 or 2 events: a state change, plus a tool change while working.
    - `var events: [ActivityEvent]` is newest first.
    - Capacity is `AppConstants.activityLogCapacity`.
    - An event equal on `(sessionKey, kind, at)` to an existing one is skipped. This prevents duplicates between the hook path and the merge path.
  - **`ActivityReplay`:** `static func events(hookLog: URL, rotated: URL?, now: Date, maxBytes: Int = AppConstants.activityReplayBytes) -> [ActivityEvent]`. It never throws: a read error gives `[]`.
  - **`DashboardState.activity: [ActivityEvent]`**, default `[]`. `VisibleProjection` keeps only the visible providers' events.
  - **`StopFailureKind` for `failed`:** take it from `PendingRequestStore`'s failure text kind. Only the enum is stored, never text.

- [ ] **Step 1: Write the failing tests.**
  - **`ActivityLogTests`:**
    - `waitingProducesNeedsApproval`
    - `questionProducesNeedsAnswer`
    - `stopProducesAnswerReady` (test D: the kind is `answerReady` and the attention is not `high`)
    - `promptProducesStartedWorking`
    - `sameToolRepeatedLogsOnce`
    - `toolChangeWhileWorkingIsSecondary`
    - `capacityDropsOldest` (201 events give 200, and the oldest is gone)
    - `duplicateAcrossSourcesSkipped`
    - `eventsCarryNoRequestText`: build events while a request with a marker text is pending; no `String` field reflected (Mirror) from any event contains the marker.
  - **`ActivityReplayTests`**, using `ShortTempDirectory` and real-shaped hook lines from `Fixtures`:
    - `replayProducesTransitionsWithRealTimes`
    - `replayReadsTailOnlyAndSkipsBadLines`: a 1 MB file with garbage lines in the middle; the replay reads at most `maxBytes`, starts at a line boundary and gives only valid events.
    - `replayMissingFileIsEmpty`
    - `replayHonours24hWindow`
  - **`DashboardEngineTests`:**
    - `ingestFeedsActivity`
    - `claudeAgentsChangeFeedsActivityOnce`: an agents-only session changes state across two `applyClaudeAgents` calls, giving one event with source `.claudeAgents`.
    - `hiddenProviderActivityProjected`
    - `activityNeverSaved`: reuses the marker-scan pattern of `requestTextIsNeverSaved`.

- [ ] **Step 2: Run** `swift test --filter "ActivityLog|ActivityReplay|DashboardEngine"`. It should fail.

- [ ] **Step 3: Implement.**
  - **In `DashboardEngine.ingest`:** for each event, take the session's snapshot before and after `sessions.apply` and call `activity.record(..., source: .hooks)` with `event.timestamp`. Add a narrow internal `SessionStateMachine.snapshot(for key:at:)` if one is needed.
  - **In `state(figures:now:)`:**
    - compare the previous merged snapshots, kept in a private `lastMerged`, with the new ones;
    - for each session whose state changed and whose change is not already in the log, record it with `source: .claudeAgents` and `at: state.since`;
    - this runs only for sessions that `ClaudeSessionMerger` took from agents. Otherwise the dedup covers it.
  - **At engine open:** run `ActivityReplay.events` off the actor's critical path, and only on the first `ingest`. Seed the log with the result, de-duplicated.
  - **Replay mechanics:** use `JSONLTailReader` to read the tail and `HookEventParser.parse(line:)` to parse it. Then run a scratch `SessionStateMachine` and an `ActivityLog`.

- [ ] **Step 4: Run** the filtered tests, then the full `swift test`.

- [ ] **Step 5: Commit** with the message `feat(core): in-memory activity log from events, agents and a launch replay`.

### Task 4: Ticker log, top bar counts and session tokens (Core)

**Files:**
- Create: `Sources/DashboardCore/Formatting/ActivityLine.swift`, which holds the row and ticker formatters
- Modify: `Formatting/TelemetryLine.swift`. Keep the file for the fallback, or fold it into `ActivityLine`; remove dead code.
- Modify: `Constants/TelemetryCopy.swift`
- Modify: `Storage/UsageStore*`, the query for today's per-session tokens
- Modify: `State/ArchiveFiguresCache.swift`, `Types/ArchiveFigures.swift`
- Modify: `DashboardState.swift`, adding `sessionTokensToday: [SessionSnapshot.ID: Int]`
- Test: `TelemetryLineTests.swift` (rename it to `ActivityLineTests.swift` if folded), `ArchiveFiguresCacheTests.swift`

**Interfaces:**
- Consumes (Task 3): `ActivityEvent`.
- Produces:
  - **`ActivityLine.ticker(events: [ActivityEvent], state: DashboardState, now: Date, calendar: Calendar) -> String`.**
    - It uses the primary events only, at most `tickerEventCount`, newest first.
    - Each item reads `"14:05 // CLAUDE NEEDS YOU"`, and items are joined by `TelemetryCopy.separator`.
    - With no events, it returns the counts: `"2 WORKING // 1 NEEDS YOU // 3 READY"`.
    - Kind words: needs-approval and needs-answer → `NEEDS YOU`, `answerReady` → `ANSWER READY`, `startedWorking` → `WORKING`, `failed` → `ERROR`, `idle` → `IDLE`, `ended` → `ENDED`.
    - A time from an earlier day uses `UsageUpdateStampFormatter`: `"YESTERDAY 23:40"`.
  - **`ActivityLine.row(_ event: ActivityEvent) -> (time: String, provider: String, text: String)`** for the stream rows. Text forms: `"Needs approval · Bash"`, `"Needs answer"`, `"Proposes a plan"`, `"Answer ready"`, `"Working"`, `"Using Read"`, `"Error · Usage limit reached"`, `"Idle"`, `"Ended"`. Reuse the existing `StopFailureKind` labels.
  - **`ArchiveFigures.sessionTokensToday: [String: Int]`**, keyed by `"provider:sessionId"`, the same format as `SessionSnapshot.ID`. It is summed over input, cache_creation, cache_read, output and reasoning for today's rows. It surfaces as `DashboardState.sessionTokensToday` and is projected like everything else.

- [ ] **Step 1: Write the failing tests.**
  - `tickerListsNewestPrimaryEvents`
  - `tickerSkipsSecondaryEvents`
  - `tickerCapsAtTen`
  - `tickerFallsBackToCounts`
  - `tickerYesterdayStamp`
  - `rowTextForEachKind`
  - `sessionTokensTodaySumsTodayOnly`, via `IngestionSandbox` with two sessions and one row from yesterday.

  Delete or replace the old `TelemetryLine` tests whose content the ticker no longer shows, and say which ones in the commit body.

- [ ] **Step 2: Run** `swift test --filter "ActivityLine|TelemetryLine|ArchiveFiguresCache"`. It must fail.

- [ ] **Step 3: Implement.**

- [ ] **Step 4: Run** the filtered tests, then the full `swift test`.

- [ ] **Step 5: Commit** with message `feat(core): ticker as an event log, per-session tokens today`.

### Task 5: App supervision wiring, header, rows, top bar, settings

**Files:**
- Modify: `Services/DashboardViewModel.swift` (`detailMode` from `initialMode`, `shown`, `RequestAttention`, `showMostUrgent()`, `unseenRequests`, clock-driven re-resolve).
- Modify: `Services/ConsolePreferencesStore.swift` (`supervisionEnabled`).
- Modify: `Types/ConsoleInputs.swift` (`ConsoleActions.showMostUrgent`, `ConsoleZones.unseen`).
- Modify: `Views/Console/DetailPanel.swift` (`DetailHeaderBar`: indicator / button), `SessionsZone.swift` (`ERRORS` group, followed `◉` marker, `new` marker), `SessionLine.swift`, `TopBar.swift` (`NEEDS YOU`, `READY`, amber alert outline on unseen).
- Modify: `Views/Settings/SettingsView.swift`, `ConsoleSettingsControls.swift` (Supervision section).
- Modify: `Constants/CopyConsole.swift`, `Copy.swift`, `ThemeConsole.swift`, `ThemeSessions.swift`.
- Modify: `Views/PreviewSessions.swift`, `Services/PreviewRenderer.swift`. Add the preview variants `manual-alert` and `overview`.

**Interfaces:**
- Consumes (Tasks 1–4): `DetailSelection.resolve(…shown:now:supervisionEnabled:)`, `initialMode`, `afterShowMostUrgent`, `DetailHeader.make`, `RequestAttention`, `SessionGroups.errors`, `PriorityLevel`.
- Produces:
  - `ConsoleActions.showMostUrgent: @MainActor () -> Void`.
  - `ConsoleZones.unseen: Set<SessionSnapshot.ID>`.
  - `ConsoleZones.followedID: SessionSnapshot.ID?`, which is the session shown in AUTO.

- [ ] **Step 1: Implement the view model.**
  - Every user choice calls `attention.userChose(at: now)`: pin, follow, show most urgent, statistics, and app start.
  - `shown` is the ID of the current detail session.
  - The minute clock tick re-resolves the detail, which keeps the 10-minute window live.
  - The preference change takes effect at once. Turning it off while in AUTO switches to `.overview`. Turning it on while in `.overview` switches to `.follow`.
- [ ] **Step 2: Header.**
  - `.auto` shows the `AUTO · SUPERVISING` indicator, a non-button label in `Theme.Palette.working` colour.
  - `.manual(isAlerting)` shows the `SHOW MOST URGENT` button. When alerting, it uses the amber style.
  - `.hidden` shows nothing.
  - Keep `DetailDismissal` (✕ / ‹ Sessions).
- [ ] **Step 3: Rows and groups.**
  - Order the groups: requests, `ERRORS`, ready, working, inactive.
  - The followed row gets the `◉` marker plus the existing outline.
  - Unseen rows get a `NEW` tag in amber, styled like ProviderTag. In Live mode they get one short highlight; in Static they get only the tag.
  - Add accessibility labels.
- [ ] **Step 4: Top bar.** Show `N WORKING · N NEEDS YOU · N READY`. When `unseen` is not empty, the NEEDS YOU count gets an amber outline.
- [ ] **Step 5: Settings.** Add a fifth section `Supervision` with the single toggle bound to the store. The other sections stay untouched.
- [ ] **Step 6: Verify.**
  - `swift build` reports 0 warnings, and the full `swift test` passes.
  - `swift build -c release` succeeds.
  - Render at 2560×720, 1280×360 and 1440×900, including `manual-alert` and `overview`. Look at them yourself.
- [ ] **Step 7: Commit** with message `feat(console): AUTO/MANUAL supervision header, alerts, errors group and setting`.

### Task 6: Activity Stream zone and the ticker as a log (App)

**Files:**
- Create: `Views/Console/ActivityZone.swift`, `Views/Console/ActivityRow.swift`.
- Modify: `DashboardLayouts.swift`, to place the zone under the sessions list in the center column of every layout.
- Modify: `DashboardView.swift`, `HUD/TelemetryTicker.swift`, which keeps its view but takes `ActivityLine.ticker`.
- Modify: `ConsolePreferencesKeys.swift` (Core), adding `activityExpanded = "activityExpanded"`, plus `ConsolePreferencesStore` and the `ThemeConsole` sizes.

**Interfaces:**
- Consumes: `DashboardState.activity`, `ActivityLine.row`, `ActivityLine.ticker`, `ConsoleActions.pin`.

- [ ] **Step 1: Zone.**
  - **Section label:** `RECENT ACTIVITY`, with a collapse chevron that works like "Inactive and ended". The expanded/collapsed state is persistent.
    - Default: open in wide.
    - Collapsed in medium and narrow.
    - Collapsed when the center column's free height is below `Theme.Activity.minimumHeight`.
  - **Contents:** a scrolling list of `ActivityRow`, showing time, provider tag, session title and text. Secondary rows are dimmed (`Theme.Opacity.secondary`).
  - **Row title:** look it up in the current sessions by `sessionKey`; fall back to `project`.
  - **Tap:** tapping a row pins that session, but only if the session still exists. Otherwise the row is inert and shows no pointer.
  - **Empty state:** the line `No activity yet`.
- [ ] **Step 2: Ticker.**
  - Feed it `ActivityLine.ticker`.
  - When the animation policy says no motion (Static or Reduce Motion), show the text left-aligned and truncated at the tail, with no scrolling. Check how `MotionLayer` behaves without motion today, and make the static case show the newest events first.
- [ ] **Step 3: Verify.** Same as Task 5, step 6. Also check by eye that the stream fits at 2560×720 under 8 rows, and that at 1280×360 it starts collapsed.
- [ ] **Step 4: Commit** with message `feat(console): recent activity stream and ticker event log`.

### Task 7: Richer detail panel, overview and README (App)

**Files:**
- Modify: `Views/Console/RequestDetail.swift`, `SessionDetail.swift`, `DetailParts.swift`, `DetailPanel.swift`.
- Create: `Views/Console/OverviewDetail.swift`, `Views/Console/TechnicalSection.swift`.
- Modify: `QuotaCard*` (label only), `CopyConsole.swift`, `ThemeConsole.swift`, `PreviewSessions.swift`, `README.md`, Core `ConsolePreferencesKeys.swift` (`technicalExpanded = "technicalExpanded"`) and `ConsolePreferencesStore`.

**Interfaces:**
- Consumes: `DetailContent.overview`, `DashboardState.activity`, `sessionTokensToday`, `integrations`, `PriorityLevel`.

- [ ] **Step 1: Request (P0).**
  - The state line reads `NEEDS YOU · Waiting for approval` (or `· Waiting for answer`), followed by the time.
  - Everything from phase 4 stays.
  - "Open in app" becomes `OPEN SESSION`, which keeps the same action.
- [ ] **Step 2: Working (P3).**
  - Show the duration and the last operation.
  - Add `RECENT ACTIVITY`: the last `detailRecentEventCount` events of this session.
  - Show `Session tokens today` only when the session has a `sessionTokensToday` entry.
  - Add `OPEN SESSION`.
  - PID, full path and liveness move into `TECHNICAL`, which is collapsed by default. Its state persists under `ConsolePreferencesKeys.technicalExpanded`.
- [ ] **Step 3: Ready (P2).** Show the completion time (`ready.since`, as HH:mm) and the `READ ANSWER` button, which does the same as OPEN SESSION. No answer preview.
- [ ] **Step 4: Error (P1).** Show the `StopFailureKind` label, the time and `OPEN SESSION`.
- [ ] **Step 5: Overview.**
  - Title `SYSTEM OPERATIONAL`.
  - Counts for working, ready and idle sessions.
  - Integration problems from `state.integrations`: each provider whose status is not OK, with its existing status text. If there are none, show `All sources connected`.
  - The last 5 events.
- [ ] **Step 6: Quota labels.**
  - The quota zone label reads `ACCOUNT QUOTA`.
  - `Tokens today` in the statistics and in the overview reads `This Mac today`.
  - The detail panel's tokens line reads `Session tokens today`.
  - Context usage is not shown anywhere.
- [ ] **Step 7: README.** In Italian, quoting English labels, update:
  - console behaviour: AUTO/MANUAL, the indicator and button, unseen alerts, the stream and the ticker;
  - the setting;
  - partial capabilities: no context usage, no answer preview, replay limited to the hook log, `claude agents` sessions with no history;
  - a manual checklist for spec tests F–N and the three window modes.
- [ ] **Step 8: Verify.** Same as Task 5, step 6. Render the request, working, ready, error and overview details at 2560×720 and 1280×360.
- [ ] **Step 9: Commit** with message `feat(console): richer detail, system overview, quota labels, README`.
