# `quota` command Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `xeneon-ai-dashboard-hook quota [--json] [--provider claude|codex|antigravity]` prints what is left of each
provider's 5-hour and weekly quota, read from the dashboard's database.

**Architecture:** A read-only `UsageStore` open, a pure `QuotaReportBuilder` that reuses the cards' rules
(`QuotaSelection`, `DashboardStateBuilder.display`), two renderers (JSON, text) and a `QuotaCommand` that ties them
together and returns stdout/stderr/exit code. `main.swift` only dispatches to it.

**Tech Stack:** Swift 6.4 strict concurrency, SwiftPM, Swift Testing, SQLite (system), no dependencies.

**Spec:** `docs/superpowers/specs/2026-12-11-quota-command-design.md`

## Global Constraints

- No network call, no process launched, nothing written: the database is opened read-only and never created,
  migrated or locked for writing; no directory is created.
- Same numbers as the quota cards: primary reading from `QuotaSelection.primary(readings:disabledSources:now:)` with
  `disabledSources: []`, each window from `DashboardStateBuilder.display(for:observedAt:recentEffectiveTokens:now:)`
  with `recentEffectiveTokens: 0`, divergence from `QuotaSelection.divergence(readings:disabledSources:now:)`.
- `status` values, verbatim: `official`, `estimated`, `notYetUsed`, `resetSinceObserved`, `unavailable`.
- JSON keys, verbatim: `generatedAt`, `providers`, `provider`, `source`, `observedAt`, `ageSeconds`,
  `sourcesDisagree`, `fiveHour`, `weekly`, `groups`, `name`, `status`, `remainingPercent`, `usedPercent`, `resetsAt`.
  ISO 8601 dates (UTC, `Z`), sorted keys, absent optionals omitted (not `null`).
- Exit codes: 0 with output; 1 when there is no database or no reading or it cannot be read (message on stderr,
  nothing on stdout); 2 for bad arguments (usage on stderr).
- Providers in `Provider.allCases` order; a provider without any reading is left out.
- Database path: `SourcePaths.resolved().database` (honours `XENEON_AI_DASHBOARD_DATA_DIR`).
- Copy (user-visible strings) lives in `Sources/DashboardCore/Constants/QuotaCommandCopy.swift`; no magic values
  elsewhere.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. Dashboard never run (no data dir, no database) → exit 1, "no readings yet" message, and no directory or file
   created. Test in Task 1 and Task 3.
2. Database being written by the running app (WAL with `-shm`), and a WAL database left without `-shm` → both read.
   Test in Task 1 (second case: open, write, close the writer, delete `-shm`, read).
3. A reading that lacks a window (Codex today: weekly only) → that window `unavailable`, the other reported. Task 2.
4. Over quota (`usedPercent` 104) → `remainingPercent` 0, `usedPercent` 104. Task 2.
5. Unknown `--provider`, a repeated flag, a stray argument → exit 2, usage on stderr, stdout empty. Task 3.

---

### Task 1: Read-only store open

**Files:**
- Modify: `Sources/DashboardCore/Storage/UsageStore.swift`
- Modify: `Sources/DashboardCore/Constants/UsageStoreSQL.swift` (URI queries, busy timeout)
- Test: `Tests/DashboardCoreTests/UsageStoreTests.swift`

**Interfaces:**
- Produces: `public convenience init(readOnlyDatabaseURL: URL) throws` on `UsageStore` (or a designated init if the
  class shape needs it). Throws `UsageStoreError` when the file is missing; never creates a directory, a file or the
  schema. Opens `file:` URI with `?mode=ro`; on a primary result code of `SQLITE_CANTOPEN` retries with
  `?immutable=1` (same pattern as `AntigravitySummaryReader`). `readings(for:)` works on it unchanged.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func readOnlyOpenReadsWhatTheWriterStored() throws  // writer UsageStore saves a codex reading (still open);
    // UsageStore(readOnlyDatabaseURL:) on the same file → readings(for: .codex) == [that reading]
@Test func readOnlyOpenReadsAWALDatabaseWithoutShm() throws // writer saves, is released, "-shm" removed → still read
@Test func readOnlyOpenOfAMissingFileThrowsAndCreatesNothing() throws
    // url in a folder that does not exist → #expect(throws: UsageStoreError.self); folder still absent afterwards
@Test func readOnlyStoreCannotWrite() throws // saving a reading through it throws
```

- [ ] **Step 2: Run** `swift test --filter UsageStoreTests` — expect FAIL (init missing).
- [ ] **Step 3: Implement** the init in `UsageStore.swift`; URI strings and timeout in `UsageStoreSQL`.
  Percent-encode the path through `URL(fileURLWithPath:).absoluteString`.
- [ ] **Step 4: Run** `swift test --filter UsageStoreTests` — expect PASS.
- [ ] **Step 5: Commit** `feat(core): open the usage store read-only`

### Task 2: Quota report model, builder and renderers

**Files:**
- Create: `Sources/DashboardCore/Types/QuotaReport.swift` (all report types)
- Create: `Sources/DashboardCore/State/QuotaReportBuilder.swift`
- Create: `Sources/DashboardCore/Formatting/QuotaReportFormatter.swift` (JSON + text)
- Create: `Sources/DashboardCore/Constants/QuotaCommandCopy.swift` (text copy; usage added in Task 3)
- Test: `Tests/DashboardCoreTests/QuotaReportTests.swift`

**Interfaces:**
- Produces:
  - `public enum QuotaWindowStatus: String, Encodable, Sendable { case official, estimated, notYetUsed, resetSinceObserved, unavailable }`
  - `public struct QuotaWindowReport: Encodable, Equatable, Sendable { status; remainingPercent: Double?; usedPercent: Double?; resetsAt: Date? }`
  - `public struct QuotaGroupReport: Encodable, Equatable, Sendable { name: String; fiveHour: QuotaWindowReport; weekly: QuotaWindowReport }`
  - `public struct ProviderQuotaReport: Encodable, Equatable, Sendable { provider: Provider; source: QuotaSource; observedAt: Date; ageSeconds: Int; sourcesDisagree: Bool; fiveHour; weekly; groups: [QuotaGroupReport] }`
  - `public struct QuotaReport: Encodable, Equatable, Sendable { generatedAt: Date; providers: [ProviderQuotaReport] }`
  - `public enum QuotaReportBuilder { public static func report(readings: [Provider: [ProviderLimits]], now: Date) -> QuotaReport }`
  - `public enum QuotaReportFormatter { static func json(_: QuotaReport) throws -> Data; static func text(_: QuotaReport, now: Date, timeZone: TimeZone) -> String }`
- Window mapping from `LimitDisplay`: `official`/`estimated` → percent, remaining, resetsAt; `notYetUsed(p)` →
  used p, remaining `display.remainingPercent`, no resetsAt; `resetSinceObserved` → resetsAt only; `unavailable` →
  nothing. Percentages rounded to one decimal. `ageSeconds` = whole seconds from `observedAt` to `now`, floored at 0.
- Text format (copy in `QuotaCommandCopy`), one block per provider:

  ```
  codex  (codexAppServer, read 40 s ago)
    5h  56% left  resets 14:32
    7d  79% left  resets Mon 09:10
  antigravity  (antigravityCLI, read 2 min ago)
    5h  88.2% left  resets 15:20
    7d  81.6% left  resets Thu 10:00
    Gemini Models          5h 88.2% left · 7d 81.6% left
    Claude and GPT models  5h 100% left · 7d 100% left
  ```

  `estimated` prefixes `~`; `notYetUsed` reads `100% left (not used yet)`; `resetSinceObserved` reads
  `reset since last read`; `unavailable` reads `no data`; a divergent provider adds ` · sources disagree` inside the
  parentheses. Age: `N s` under 60 s, `N min` under 60 min, else `N h`. Reset time `HH:mm` when on `now`'s day in
  `timeZone`, else `EEE HH:mm` (POSIX locale). Groups listed only when there are two or more.

- [ ] **Step 1: Write the failing tests** (fixed `now`, readings built in the test)

```swift
@Test func freshReadingIsOfficialWithRemainingAndReset()   // used 44 → remaining 56, status .official
@Test func readingOlderThanStaleAgeIsEstimated()            // observed 31 min before now → .estimated
@Test func missingWindowIsUnavailable()                     // codex reading with weekly only → fiveHour.status == .unavailable, no percents
@Test func overQuotaLeavesZero()                            // used 104 → remainingPercent 0, usedPercent 104
@Test func elapsedWindowIsResetSinceObserved()              // resetsAt < now → .resetSinceObserved, resetsAt kept, no percents
@Test func notYetUsedWindowIsAllLeft()                      // LimitWindow.notYetUsed(usedPercent: 0, …) → remaining 100
@Test func freshProviderFetchWinsOverNewerSnapshot()        // codexAppServer fresh vs newer codexRollout → source .codexAppServer
@Test func disagreeingFreshSourcesAreFlagged()              // 5h 10 vs 40, both fresh → sourcesDisagree
@Test func antigravityGroupsAreReported()                   // two groups → names and percents in order
@Test func providersWithoutReadingsAreLeftOut()             // only codex given → providers.map(\.provider) == [.codex]
@Test func jsonUsesTheSpecKeysAndOmitsAbsentValues()        // decode as [String: Any]: keys set, "resetsAt" absent for .unavailable, dates end in "Z"
@Test func textMatchesTheSpecLayout()                       // exact string for one codex reading, timeZone UTC
```

- [ ] **Step 2: Run** `swift test --filter QuotaReportTests` — expect FAIL (types missing).
- [ ] **Step 3: Implement** the types, builder and formatter (JSONEncoder `.iso8601`, `.sortedKeys`).
- [ ] **Step 4: Run** `swift test --filter QuotaReportTests` — expect PASS.
- [ ] **Step 5: Commit** `feat(core): build and render the quota report`

### Task 3: `quota` subcommand, usage and README

**Files:**
- Create: `Sources/DashboardCore/State/QuotaCommand.swift`
- Modify: `Sources/DashboardCore/Constants/QuotaCommandCopy.swift` (subcommand name, flags, usage, error lines)
- Modify: `Sources/DashboardCore/Constants/HookCommandCopy.swift` (usage line adds
  `| quota [--json] [--provider claude|codex|antigravity]`)
- Modify: `Sources/xeneon-ai-dashboard-hook/main.swift` (one `case` that writes the result and exits)
- Modify: `README.md`, `README.it.md` (new section after the Homebrew one: "Asking for the remaining quota" /
  "Chiedere la quota residua", both formats with an example, the path inside the app for a source install,
  and that the numbers are as fresh as the running dashboard)
- Test: `Tests/DashboardCoreTests/QuotaCommandTests.swift`

**Interfaces:**
- Consumes: Task 1 init, Task 2 builder and formatter.
- Produces:
  - `public struct QuotaCommand { public struct Options: Equatable { json: Bool; provider: Provider? }; public static func parse(_ arguments: [String]) -> Options? }`
    (arguments after `quota`; `--json` at most once, `--provider <name>` at most once with a `Provider` raw value,
    nothing else)
  - `public struct QuotaCommandResult: Equatable { stdout: Data; stderr: String; exitCode: Int32 }`
  - `public static func run(arguments: [String], databaseURL: URL, now: Date, timeZone: TimeZone) -> QuotaCommandResult`
- `main.swift`: `case QuotaCommandCopy.subcommand:` → `run(arguments: Array(arguments.dropFirst()), databaseURL: paths.database, now: Date(), timeZone: .current)`, write stdout/stderr, `exit(result.exitCode)`.

- [ ] **Step 1: Write the failing tests** (temp folder per test, a writer `UsageStore` to seed)

```swift
@Test func parsesFlagsInAnyOrder()            // ["--provider","codex","--json"] → Options(json: true, provider: .codex)
@Test func rejectsBadArguments()              // ["--provider","gpt"], ["--json","--json"], ["extra"], ["--provider"] → nil
@Test func badArgumentsExitTwoWithUsage()     // exitCode 2, stdout empty, stderr == usage
@Test func missingDatabaseExitsOneAndCreatesNothing() // exitCode 1, stdout empty, folder still absent
@Test func emptyDatabaseExitsOne()            // schema but no reading → exitCode 1
@Test func providerFilterKeepsOne()           // codex + antigravity stored, --provider codex --json → one provider
@Test func defaultOutputIsText()              // stdout equals QuotaReportFormatter.text(...) for the same now
@Test func unreadableRowExitsOne()            // a row with invalid JSON inserted through a raw SQLiteConnection → exitCode 1
```

- [ ] **Step 2: Run** `swift test --filter QuotaCommandTests` — expect FAIL.
- [ ] **Step 3: Implement** `QuotaCommand`, the copy, the `main.swift` case, the usage line; then the README sections.
- [ ] **Step 4: Run** `swift test` — expect all pass; `swift build -c release` — expect 0 warnings.
- [ ] **Step 5: Manual check** against the real database (read-only):
  `.build/release/xeneon-ai-dashboard-hook quota` and `… quota --json | python3 -m json.tool` — expect the three
  providers with the numbers of the cards; `XENEON_AI_DASHBOARD_DATA_DIR=/nonexistent … quota; echo $?` → `1`.
- [ ] **Step 6: Commit** `feat: quota command for agents and scripts` (code) and `docs: the quota command` (READMEs).
