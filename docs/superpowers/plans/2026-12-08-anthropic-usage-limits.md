# Anthropic Usage Limits Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Edge Dashboard reads Claude's 5h and weekly limits from Anthropic's usage endpoint every 5 minutes, using Claude Code's own OAuth token from the Keychain, so the limits stay current when only the Claude desktop app is used.

**Architecture:**
- DashboardCore gets the pure and testable parts:
  - a parser for the endpoint's JSON;
  - a credential reader that runs `/usr/bin/security` through the existing `ShellCommandRunner`;
  - an HTTP client with an injectable `URLSession`;
  - a pure poll schedule (backoff, 401 handling);
  - `DashboardEngine.storeLimits`, which merges the result into the existing limits store.
- The app gets an `AnthropicUsagePoller` (MainActor task loop) that reads the credential, fetches the limits, hands them to the view model, and exposes a menu toggle and a status line.

**Tech Stack:** Swift 6.4 strict concurrency, SwiftPM, Swift Testing, Foundation `URLSession`, no new dependencies.

**Spec:** docs/superpowers/specs/2026-12-08-anthropic-usage-limits-design.md (extends docs/superpowers/specs/2026-12-08-edge-agent-dashboard-design.md)

## Global Constraints

- **Endpoint:** `GET https://api.anthropic.com/api/oauth/usage`.
  - Headers: `Authorization: Bearer <accessToken>`, `anthropic-beta: oauth-2025-04-20`, `User-Agent: edge-dashboard`.
  - Only GET, only host `api.anthropic.com`.
- **Response fields used:** `five_hour` and `seven_day`, each `{ "utilization": <0–100 number>, "resets_at": <ISO 8601 string with fractional seconds and offset> }`. Every other field is ignored. A missing or `null` window gives `nil` for that window.
- **Credential:** Keychain generic password, service `Claude Code-credentials`. Read with `/usr/bin/security find-generic-password -s "Claude Code-credentials" -w`. The output is JSON; `claudeAiOauth.accessToken` (string) and `claudeAiOauth.expiresAt` (epoch milliseconds).
- **Token handling:**
  - The token is never written to disk, logged, put in process arguments or error strings, nor kept beyond one poll.
  - `refreshToken` is never read or used.
  - An expired token (`expiresAt` ≤ now) means no request.
- **Poll interval:** 300 s. One poll at start and one on Mac wake.
- **Backoff:** on 429 or 5xx or a network error, the delay doubles from 300 s up to a cap of 1800 s; it resets to 300 s after a success.
- **401:** no further request until the credential's `expiresAt` differs from the one that got the 401.
- **Request timeout:** 10 s.
- **Merge:** a fetched `ProviderLimits(.claude)` is merged with the stored one window by window. The newer `observedAt` wins each window it has; a window it lacks keeps the stored value. It is stored through the existing `UsageStore.saveLimits`.
- **Menu:**
  - a toggle "Leggi limiti da Anthropic", default on, persisted in UserDefaults; off means no Keychain read and no network request;
  - a disabled status line "Limiti Anthropic: aggiornati alle HH:mm" or "Limiti Anthropic: non disponibili".
- **Code conventions:**
  - Dev standards: constants in `Constants/`, types in `Types/`, no magic values, small focused files, logic out of views, Italian UI copy in `Copy.swift`.
  - Tests never touch the real network or Keychain: inject the command runner and use a `URLProtocol` stub.

## Review Focus

1. **Token expires while the app runs.** The poll must skip without a request and pick up the new token after Claude Code refreshes it. Test in Task 2, `UsagePollScheduleTests`.
2. **Anthropic changes the response shape**, for example a window becomes `null` or the field is renamed. The parser returns `nil` for that window; the other window still updates; nothing crashes. Test in Task 1.
3. **No network or a 5xx for hours.** Backoff caps at 1800 s, the last limits stay shown, and the existing "~" marker appears after 30 min. Test in Task 2.
4. **The status line and the API both write limits.** An older status-line file must not overwrite a newer API value, and the reverse; the window-level merge keeps the newest. Test in Task 2, `DashboardEngineTests`.
5. **Toggle off.** No `security` process and no request at all. The app target has no test target, so Task 3 enforces this by structure: the loop is stopped and the reader is never called while disabled. It is verified in the Task 3 manual check (toggle off, then `pgrep -f "find-generic-password"` stays empty across one interval forced with `pollNow()`).

---

### Task 1: Parser, credential reader, constants and types

**Files:**
- Create: `Sources/DashboardCore/Constants/AnthropicUsageKeys.swift`. URL, header names and values, Keychain service, security command, JSON keys `five_hour`, `seven_day`, `utilization`, `resets_at`, `claudeAiOauth`, `accessToken`, `expiresAt`.
- Modify: `Sources/DashboardCore/Constants/AppConstants.swift`. Add `usagePollInterval: TimeInterval = 300`, `usagePollMaxBackoff: TimeInterval = 1800`, `usageRequestTimeout: TimeInterval = 10`, `credentialReadTimeout: TimeInterval = 5`, `millisecondsPerSecond: Double = 1000`.
- Create: `Sources/DashboardCore/Types/AnthropicUsage.swift`, containing:
  - `ClaudeCredential` (`accessToken: String`, `expiresAt: Date`; `Sendable`; `description` must not print the token);
  - `UsageFetchOutcome` (`.limits(ProviderLimits)`, `.unauthorized`, `.retryLater`, `.failed(String)`).
- Create: `Sources/DashboardCore/Parsing/AnthropicUsageParser.swift`: `public enum AnthropicUsageParser { public static func parse(data: Data, observedAt: Date) -> ProviderLimits? }`. It uses `TimestampParser` for `resets_at` and window minutes `AppConstants.fiveHourMinutes` / `weeklyMinutes`. It returns nil when both windows are missing.
- Create: `Sources/DashboardCore/Integration/ClaudeCredentialReader.swift`: `public struct ClaudeCredentialReader: Sendable { public init(run: @escaping @Sendable () -> Data = ClaudeCredentialReader.securityCommand); public func read() -> ClaudeCredential? }`. The default `run` calls `ShellCommandRunner.run(AnthropicUsageKeys.securityCommand, stdin: Data(), environment: [:], timeout: AppConstants.credentialReadTimeout, killGrace: …)`.
- Create: `Tests/DashboardCoreTests/Fixtures/anthropic-usage.json`. Trimmed from the real response:

```json
{"five_hour":{"utilization":18.0,"utilization_precise":17.6,"resets_at":"2026-12-08T17:30:00.357648+00:00"},
 "seven_day":{"utilization":32.0,"utilization_precise":31.9,"resets_at":"2026-12-09T00:00:00.357666+00:00"},
 "seven_day_opus":null,"extra_usage":{"is_enabled":false}}
```

- Test: `Tests/DashboardCoreTests/AnthropicUsageParserTests.swift` and `Tests/DashboardCoreTests/ClaudeCredentialReaderTests.swift`.

**Interfaces:**
- Consumes: `ProviderLimits`, `LimitWindow`, `TimestampParser.parse(_:) -> Date?`, `ShellCommandRunner.run`.
- Produces: `AnthropicUsageParser.parse(data:observedAt:) -> ProviderLimits?`, `ClaudeCredentialReader.read() -> ClaudeCredential?`, `ClaudeCredential`, `UsageFetchOutcome`, `AnthropicUsageKeys`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func parsesBothWindowsFromRealShape() throws {
    let data = try fixture("anthropic-usage.json")
    let limits = try #require(AnthropicUsageParser.parse(data: data, observedAt: Date(timeIntervalSince1970: 1_796_736_945)))
    #expect(limits.provider == .claude)
    #expect(limits.fiveHour?.usedPercent == 18)
    #expect(limits.fiveHour?.windowMinutes == 300)
    #expect(limits.fiveHour?.resetsAt == ISO8601DateFormatter().date(from: "2026-12-08T17:30:00Z")!.addingTimeInterval(0.357648))
    #expect(limits.weekly?.usedPercent == 32)
    #expect(limits.weekly?.windowMinutes == 10080)
}
@Test func nullWindowIsNilOtherStillParsed()      // {"five_hour":null,"seven_day":{…}} → fiveHour nil, weekly set
@Test func resetsAtWithoutFractionParses()        // "2026-12-09T00:00:00+00:00"
@Test func bothMissingGivesNil()                  // {} and {"five_hour":null,"seven_day":null} → nil
@Test func notJSONGivesNil()
@Test func booleanUtilizationRejected()           // "utilization": true → that window nil

@Test func readsTokenAndExpiry() {
    let reader = ClaudeCredentialReader(run: { Data(#"{"claudeAiOauth":{"accessToken":"t-1","expiresAt":1796763000000,"refreshToken":"r"}}"#.utf8) })
    let credential = reader.read()
    #expect(credential?.accessToken == "t-1")
    #expect(credential?.expiresAt == Date(timeIntervalSince1970: 1_796_763_000))
}
@Test func emptyOutputGivesNil()                  // run returns Data() → nil
@Test func missingAccessTokenGivesNil()
@Test func descriptionHidesToken()                // String(describing: credential) does not contain "t-1"
```

Compare the `resetsAt` assertion within 0.001 s if exact equality is fragile with `TimestampParser`'s precision.

- [ ] **Step 2: Run the tests to verify they fail**

Run: `swift test --filter "AnthropicUsageParserTests|ClaudeCredentialReaderTests"`
Expected: build FAIL, because the types are not defined.

- [ ] **Step 3: Implement the constants, the types, `AnthropicUsageParser.parse` and `ClaudeCredentialReader.read`**

Number parsing follows `ClaudeLimitsParser`: JSON numbers only, booleans rejected.

- [ ] **Step 4: Run the tests to verify they pass**

Run: `swift test --filter "AnthropicUsageParserTests|ClaudeCredentialReaderTests"`
Expected: PASS. Then run `swift test`: all green.

- [ ] **Step 5: Commit**

```bash
git add Sources/DashboardCore Tests/DashboardCoreTests
git commit -m "feat(core): parse Anthropic usage limits and read Claude Code credential"
```

---

### Task 2: HTTP client, poll schedule, engine merge

**Files:**
- Create: `Sources/DashboardCore/Integration/AnthropicUsageClient.swift`: `public struct AnthropicUsageClient: Sendable { public init(session: URLSession = .shared); public func fetch(token: String, now: Date) async -> UsageFetchOutcome }`.
  - Status mapping:
    - 200 with parsed limits → `.limits`;
    - 200 that does not parse → `.failed("risposta non riconosciuta")`;
    - 401 or 403 → `.unauthorized`;
    - 429, 5xx or a transport error → `.retryLater`;
    - any other status → `.failed("HTTP <code>")`.
  - The timeout is `AppConstants.usageRequestTimeout`. The token is never included in an outcome string.
- Create: `Sources/DashboardCore/State/UsagePollSchedule.swift`. A pure value type:
  - `public struct UsagePollSchedule: Sendable { public init(); public func shouldRequest(credential: ClaudeCredential?, now: Date) -> Bool; public mutating func record(_ outcome: UsageFetchOutcome, credential: ClaudeCredential); public var nextDelay: TimeInterval { get } }`.
  - `shouldRequest` is false when the credential is nil, when it is expired, or when its `expiresAt` equals the one that got `.unauthorized`.
  - `nextDelay` is 300 after a success, or `min(previous * 2, 1800)` after `.retryLater` or `.failed`, starting from 300.
- Create: `Sources/DashboardCore/State/LimitsMerger.swift`: `enum LimitsMerger { static func merge(_ incoming: ProviderLimits, into stored: ProviderLimits?) -> ProviderLimits }`. It merges window by window: an incoming window wins when `incoming.observedAt >= stored.observedAt`, or when the stored window is nil. The result's `observedAt` is the max of the two.
- Modify: `Sources/DashboardCore/State/DashboardEngine.swift`. Add `public func storeLimits(_ limits: ProviderLimits, now: Date) throws -> DashboardState`. It merges with `store.latestLimits(for:)`, saves, and returns the state built with `figures.figures(now:after: ArchiveChanges(hasNewLimits: true))`.
- Modify: `Sources/DashboardCore/Ingestion/IngestionService.swift`. The status-line path (`ingestClaudeLimits`) must also go through `LimitsMerger`, so that an older status-line file cannot erase a window the API set.
- Test: `Tests/DashboardCoreTests/AnthropicUsageClientTests.swift` (with a `URLProtocol` stub; ephemeral `URLSessionConfiguration` with `protocolClasses`), `UsagePollScheduleTests.swift`, `LimitsMergerTests.swift`, plus additions to `DashboardEngineTests.swift`.

**Interfaces:**
- Consumes: from Task 1 `AnthropicUsageParser`, `ClaudeCredential`, `UsageFetchOutcome`, `AnthropicUsageKeys`; `UsageStore.saveLimits` / `latestLimits(for:)`; `ArchiveChanges(hasNewLimits:)`.
- Produces: `AnthropicUsageClient.fetch(token:now:) async -> UsageFetchOutcome`, `UsagePollSchedule`, `DashboardEngine.storeLimits(_:now:) throws -> DashboardState`.

- [ ] **Step 1: Write the failing tests**

```swift
// Client (stub records the last request)
@Test func sendsBearerBetaAndUserAgentToUsageURL()   // method GET, url == AnthropicUsageKeys.usageURL, 3 headers exact
@Test func ok200GivesLimits()                        // body = fixture → .limits with fiveHour 18
@Test func unauthorized401()                         // → .unauthorized
@Test func tooMany429AndServer503RetryLater()        // → .retryLater
@Test func transportErrorRetryLater()                // stub fails with URLError(.notConnectedToInternet)
@Test func unparsable200Failed()                     // "{}" → .failed, message has no token

// Schedule
@Test func noCredentialOrExpiredMeansNoRequest()
@Test func backoffDoublesAndCapsThenResets()         // retryLater ×4 → 600,1200,1800,1800; limits → 300
@Test func unauthorizedBlocksUntilExpiryChanges()    // same expiresAt → false; new expiresAt → true

// Merger
@Test func newerIncomingReplacesBothWindows()
@Test func incomingMissingWindowKeepsStored()
@Test func olderIncomingDoesNotOverwrite()           // incoming.observedAt < stored → stored windows kept

// Engine
@Test func storeLimitsShowsOfficialPercentImmediately() // engine with sandbox store; storeLimits → state limits claude fiveHour official 18
@Test func olderStatusLineFileDoesNotEraseApiLimits()   // storeLimits(now) then claude-limits.json with older observed_at + refresh → still 18
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `swift test --filter "AnthropicUsageClientTests|UsagePollScheduleTests|LimitsMergerTests|DashboardEngineTests"`
Expected: build FAIL.

- [ ] **Step 3: Implement the client, the schedule, the merger, `storeLimits`, and the status-line merge path**

- [ ] **Step 4: Run the tests to verify they pass**

Run the same filter, then `swift test`. Expected: all green.

- [ ] **Step 5: Commit**

```bash
git add Sources/DashboardCore Tests/DashboardCoreTests
git commit -m "feat(core): usage client, poll schedule and window-level limits merge"
```

---

### Task 3: App poller, menu, docs

**Files:**
- Create: `Sources/EdgeDashboard/Services/AnthropicUsagePoller.swift`:
  - `@MainActor @Observable final class AnthropicUsagePoller`, built with `init(reader: ClaudeCredentialReader = .init(), client: AnthropicUsageClient = .init(), apply: @escaping (ProviderLimits) async -> Void)`.
  - Members: `isEnabled: Bool` (persisted with `ShellSettings.anthropicLimitsKey`, default true), `lastSuccess: Date?`, `func start()`, `func stop()`, `func pollNow()`.
  - The loop: read the credential (off the main thread, `Task.detached`, because `security` blocks); `schedule.shouldRequest`; fetch; `record`; sleep `schedule.nextDelay`.
  - Disabled means the loop stops and no reader call is made.
  - Wake: observe `NSWorkspace.didWakeNotification`, then `pollNow()`.
- Modify: `Sources/EdgeDashboard/Services/DashboardViewModel.swift`. Add `func applyLimits(_ limits: ProviderLimits) async`, which calls `engine.storeLimits` through the existing ordered `update` path.
- Modify: `Sources/EdgeDashboard/Services/AppController.swift`. Own the poller, start it in `start()`, stop it in `stop()`.
- Modify: `Sources/EdgeDashboard/Views/MenuBarContent.swift`. Add the toggle `Copy.anthropicLimitsToggle` and a disabled status `Text`: `Copy.anthropicLimitsUpdated(at:)` / `Copy.anthropicLimitsUnavailable`.
- Modify: `Sources/EdgeDashboard/Constants/Copy.swift`. Add "Leggi limiti da Anthropic", "Limiti Anthropic: aggiornati alle HH:mm" (24 h, using the existing formatter style) and "Limiti Anthropic: non disponibili".
- Modify: `Sources/EdgeDashboard/Constants/ShellSettings.swift`. Add `anthropicLimitsKey = "readAnthropicLimits"`.
- Modify: `README.md`.
  - Privacy section: the one outbound GET with your own token, how to turn it off, and that the token is read from the Keychain and never stored.
  - Limits section: two sources, newest wins.
- Modify: `docs/superpowers/specs/2026-12-08-edge-agent-dashboard-design.md`. Change the "tutto locale" constraint line to: "nessun dato lascia il Mac, tranne una lettura GET dei propri limiti da Anthropic, disattivabile (vedi 2026-12-08-anthropic-usage-limits-design.md)".
- Test: `Tests/DashboardCoreTests/` only covers Core. The poller logic is thin, because the schedule is already tested. If the app target has no test target, verify by a manual run under `EDGE_DASHBOARD_DATA_DIR=<scratch>`, then check `claude-limits` rows in the scratch DB. Do not run the installed app.

**Interfaces:**
- Consumes: Task 1 `ClaudeCredentialReader`; Task 2 `AnthropicUsageClient`, `UsagePollSchedule`, `DashboardEngine.storeLimits`.
- Produces: the menu toggle and status; README and spec updates.

- [ ] **Step 1: Implement the poller, wiring, menu and copy**

- [ ] **Step 2: Build**

Run: `swift build`
Expected: no warnings or errors under strict concurrency.

- [ ] **Step 3: Manual check, real network, scratch data dir only**

Run: `EDGE_DASHBOARD_DATA_DIR=$(mktemp -d) .build/debug/EdgeDashboard` for about 20 s, then quit. Then run `sqlite3 <dir>/dashboard.sqlite "select json from limits where provider='claude'"`.
Expected: a row with `fiveHour.usedPercent` matching Anthropic's current value. Do not print or log the token.

- [ ] **Step 4: Update the README and the spec line; regenerate the preview PNGs only if layout changed (it should not)**

- [ ] **Step 5: Run `swift test` (all green) and commit**

```bash
git add Sources/EdgeDashboard README.md docs/superpowers/specs/2026-12-08-edge-agent-dashboard-design.md
git commit -m "feat(app): poll Claude limits from Anthropic with menu toggle"
```
