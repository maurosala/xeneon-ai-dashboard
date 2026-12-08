# Edge Agent Dashboard — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Before writing code also load the `dev-standards` skill (Mauro's rules).

**Goal:** App nativa macOS, ottimizzata per lo Xeneon Edge (2560×720) ma usabile come finestra ridimensionabile su qualsiasi schermo, che mostra limiti abbonamento, sessioni degli agenti (in evidenza quelle che aspettano Mauro) e statistiche token di Claude Code e Codex.

**Architecture:** Pacchetto SwiftPM con tre target: `DashboardCore` (libreria pura: parsing log, macchina a stati sessioni, archivio SQLite, calcolo stato dashboard — tutta la logica, tutta testata), `EdgeDashboard` (app SwiftUI: finestra sull'Edge, menu bar, solo presentazione), `edge-dashboard-hook` (piccolo eseguibile chiamato dagli hook e dalla status line di Claude Code; scrive file che l'app legge). Comunicazione app↔hook solo via file in `~/Library/Application Support/EdgeDashboard/`.

**Tech Stack:** Swift 6.4, SwiftUI, macOS 27, SwiftPM, `import SQLite3` di sistema (nessuna dipendenza esterna), Swift Testing (`import Testing`), FSEvents (`DispatchSource`/`FSEventStream`), IOKit power assertions.

**Spec:** `docs/superpowers/specs/2026-12-08-edge-agent-dashboard-design.md` · Mockup: `docs/mockups/layout-options.html` (opzione A)

## Global Constraints

- Solo locale: nessuna chiamata di rete, nessun dato fuori dal Mac.
- Nessuna dipendenza esterna (solo SDK Apple).
- Dati app: `~/Library/Application Support/EdgeDashboard/` (`dashboard.sqlite`, `hook-events.jsonl`, `claude-limits.json`).
- Fonti in sola lettura: `~/.claude/projects/**/*.jsonl`, `~/.codex/sessions/**/rollout-*.jsonl`. Mai scriverci.
- `~/.codex/config.toml` non va toccato (la voce `notify` è già usata da Computer Use).
- `~/.claude/settings.json`: si aggiungono hook e si incapsula la status line, mai si sostituisce/rimuove ciò che c'è. Backup prima di scrivere. Disinstallazione ripristina esattamente.
- L'hook non deve mai bloccare né rompere Claude Code: esce sempre con codice 0, timeout breve.
- Token "effettivi" = `input + cache_creation + output` (Claude) / `input − cached_input + output` (Codex). Letture da cache escluse. L'archivio conserva le categorie grezze.
- Stati sessione: `waiting(.permission|.question)` non scade mai; `waiting(.finished)` → `idle` dopo **2 h**; `working` senza eventi → `idle` dopo **10 min**; `SessionEnd` → rimossa.
- Limiti Claude senza dato ufficiale: "n/d" + token effettivi ultime 5 h. Mai % stimate.
- Statistiche: ultimi **14 giorni**, giorni nel fuso locale.
- Display, due modalità: **Edge** = senza bordi a tutto schermo sullo schermo il cui nome contiene `XENEON EDGE` o con 2560×720 pixel (predefinita se presente); **Finestra** = finestra normale ridimensionabile su qualsiasi schermo, frame ricordato (usata se l'Edge manca). Nessun salto automatico verso l'Edge se collegato dopo.
- Layout adattivo: rapporto L/A ≥ **2,2** → tre colonne; altrimenti larghezza ≥ **900 pt** → due colonne (limiti+statistiche | sessioni); sotto → una colonna (attesa, limiti, al lavoro, statistiche). Scala testi/anelli = `clamp(min(L/2560, A/720), 0.6, 1.6)`.
- Schermi sempre accesi mentre l'app gira (`kIOPMAssertPreventUserIdleDisplaySleep`), sospendibile dal menu.
- Colori: Claude `#D97757`, Codex `#5FA8FF`, attesa `#F0A93B`, al lavoro `#3ECF8E`, fondo `#0B0D10`.
- Standard di Mauro: costanti in `Constants/`, tipi in `Types/`, niente magic values, logica fuori dalle View, file piccoli raggruppati per dominio.

## Review Focus

1. **Stesso messaggio Claude su più righe**: Claude Code scrive una riga per ogni blocco di contenuto, ripetendo lo stesso `message.id` e lo stesso `usage` → senza deduplica i token raddoppiano/triplicano. Atteso: un record per `message.id`. (Test in Task 2 e Task 5.)
2. **Riga JSONL scritta a metà mentre la leggiamo**: atteso nessuna riga persa o corrotta; la riga incompleta si rilegge al giro dopo. Anche file troncato/ricreato → si riparte da 0. (Test in Task 4.)
3. **Hook quando l'app non gira / cartella dati assente / disco pieno**: atteso Claude Code non nota nulla — exit 0, output status line identico a quello del comando originale anche se il salvataggio fallisce. (Test in Task 6.)
4. **Confini del giorno nel fuso locale** (mezzanotte, cambio ora legale): un messaggio alle 00:30 locali conta per il nuovo giorno. (Test in Task 5.)
5. **Finestra ridimensionata molto piccola o a forme strane / Edge scollegato con app in modalità Edge**: atteso layout che passa alla forma adatta senza testi tagliati o sovrapposti; con Edge scollegato l'app passa a modalità Finestra invece di sparire. (Test `LayoutMode` in Task 10; display verificato a mano in Task 11.) Collegato: limiti con `resetsAt` passato mostrati come `~0%` (Task 8).

---

## File Structure

```
Package.swift
Sources/
  DashboardCore/
    Constants/AppConstants.swift        soglie, intervalli, nomi file, 14 giorni
    Constants/SourcePaths.swift         percorsi fonti e cartella dati (iniettabili per i test)
    Types/Provider.swift                enum Provider { claude, codex }
    Types/Usage.swift                   TokenUsage, UsageRecord, DailyTokens, ProjectShare
    Types/Sessions.swift                SessionState, WaitReason, SessionEvent, SessionSnapshot
    Types/Limits.swift                  LimitWindow, ProviderLimits, LimitDisplay
    Types/DashboardState.swift          DashboardState (ciò che la UI mostra)
    Types/Layout.swift                  LayoutMode, WindowMode, LayoutMetrics (calcolo puro di forma e scala)
    State/DisplayRules.swift            isEdge(name:pixelWidth:pixelHeight:), initialWindowMode(saved:isEdgeConnected:)
    Formatting/Formatters.swift         DurationFormatter, TokenFormatter
    Parsing/ClaudeTranscriptParser.swift
    Parsing/CodexRolloutParser.swift
    Parsing/HookEventParser.swift
    Parsing/ClaudeLimitsParser.swift
    Ingestion/JSONLTailReader.swift
    Ingestion/IngestionService.swift
    Storage/UsageStore.swift
    State/SessionStateMachine.swift
    State/DashboardStateBuilder.swift
    Integration/ClaudeSettingsPatcher.swift
  EdgeDashboard/
    EdgeDashboardApp.swift              @main, MenuBarExtra
    Constants/Theme.swift               colori, font, spaziature
    Services/DisplayLocator.swift
    Services/EdgeWindowController.swift
    Services/DisplayWakeAssertion.swift
    Services/FileWatcher.swift
    Services/DashboardViewModel.swift
    Views/DashboardView.swift
    Views/LimitsColumn.swift            + LimitRing
    Views/SessionsColumn.swift          + SessionRow
    Views/StatsColumn.swift             + TokenBars
    Views/PreviewData.swift
  edge-dashboard-hook/
    main.swift                          sottocomandi: hook, statusline, install, uninstall
Tests/DashboardCoreTests/
  Fixtures/claude-transcript.jsonl, codex-rollout.jsonl, hook-events.jsonl, statusline-input.json
  *Tests.swift (uno per modulo)
scripts/
  build-app.sh                          build release → dist/EdgeDashboard.app
  install.sh / uninstall.sh             app in ~/Applications, LaunchAgent, integrazione Claude Code
resources/
  Info.plist                            LSUIElement = true
  com.maurosala.edge-dashboard.plist    LaunchAgent (RunAtLoad, KeepAlive)
```

---

### Task 1: Pacchetto e tipi di base

**Files:**
- Create: `Package.swift`, `.gitignore` (`.build/`, `dist/`, `.superpowers/`), tutti i file in `Sources/DashboardCore/Constants/` e `Sources/DashboardCore/Types/`, `Sources/EdgeDashboard/EdgeDashboardApp.swift` (stub vuoto che compila), `Sources/edge-dashboard-hook/main.swift` (stub)
- Test: `Tests/DashboardCoreTests/UsageTests.swift`

**Interfaces:**
- Produces:
  - `enum Provider: String, Codable, CaseIterable, Sendable { case claude, codex }`
  - `struct TokenUsage: Codable, Equatable, Sendable { input, cacheCreation, cacheRead, output, reasoning: Int; var effectiveTotal: Int }`
  - `struct UsageRecord: Equatable, Sendable { id: String; provider: Provider; sessionId: String; project: String; timestamp: Date; tokens: TokenUsage }`
  - `struct DailyTokens: Equatable, Sendable { day: Date; byProvider: [Provider: Int] }`
  - `struct ProjectShare: Equatable, Sendable { project: String; fraction: Double }`
  - `enum WaitReason: String, Codable, Sendable { permission, question, finished }`
  - `enum SessionState: Equatable, Sendable { case waiting(WaitReason, since: Date), working(since: Date), idle(since: Date) }`
  - `struct SessionEvent: Equatable, Sendable { enum Kind { promptSubmitted, toolStarted(String), notification(WaitReason, message: String?), stopped, started, ended }; provider; sessionId; project; timestamp; kind }`
  - `struct SessionSnapshot: Equatable, Identifiable, Sendable { id: String (= provider:sessionId); provider; project; state: SessionState; lastAction: String? }`
  - `struct LimitWindow: Equatable, Sendable { usedPercent: Double; windowMinutes: Int; resetsAt: Date }`
  - `struct ProviderLimits: Equatable, Sendable { provider; fiveHour: LimitWindow?; weekly: LimitWindow?; observedAt: Date }`
  - `enum LimitDisplay: Equatable, Sendable { case official(Double, resetsAt: Date), resetSinceObserved(resetsAt: Date) /* "~0%" */, unavailable(recentEffectiveTokens: Int) /* "n/d" */ }`
  - `struct ProviderLimitDisplay: Equatable, Sendable { fiveHour: LimitDisplay; weekly: LimitDisplay }`
  - `struct DashboardState: Equatable, Sendable { limits: [Provider: ProviderLimitDisplay]; sessions: [SessionSnapshot]; waitingCount, workingCount: Int; daily: [DailyTokens]; todayTotal: Int; topProjectsToday: [ProjectShare]; ingestionError: String? }`
  - `AppConstants`: `finishedWaitExpiry = 2 * 3600`, `workingIdleExpiry = 10 * 60`, `statsDays = 14`, `topProjectsCount = 3`, `recentSessionWindow = 24 * 3600`, `ingestDebounce = 0.5`, `clockTick = 5`, `fiveHourMinutes = 300`, `weeklyMinutes = 10080`, nomi file dati.
  - `SourcePaths`: `struct SourcePaths { claudeProjects, codexSessions, dataDir: URL; static let standard }` + URL derivati (`database`, `hookEvents`, `claudeLimits`).

- [ ] **Step 1:** `git init` (se la cartella non è già un repo). Scrivi `Package.swift` (platform `.macOS("27.0")`, tools 6.x, target `DashboardCore`, executable `EdgeDashboard` e `edge-dashboard-hook` dipendenti da `DashboardCore`, test target). Link `SQLite3` di sistema via `linkerSettings: [.linkedLibrary("sqlite3")]`.
- [ ] **Step 2: Test che fallisce**
```swift
@Test func effectiveTotalExcludesCacheReads() {
    let claude = TokenUsage(input: 2, cacheCreation: 1677, cacheRead: 166237, output: 421, reasoning: 219)
    #expect(claude.effectiveTotal == 2100)   // 2 + 1677 + 421; reasoning già incluso in output
}
```
- [ ] **Step 3:** `swift test --filter UsageTests` → FAIL (tipo mancante).
- [ ] **Step 4:** Implementa costanti e tipi sopra. `effectiveTotal = input + cacheCreation + output`.
- [ ] **Step 5:** `swift build && swift test` → PASS, tutti e tre i target compilano.
- [ ] **Step 6: Commit** `feat: package skeleton and core types`

---

### Task 2: Parser trascrizioni Claude Code

**Files:**
- Create: `Sources/DashboardCore/Parsing/ClaudeTranscriptParser.swift`, `Tests/DashboardCoreTests/Fixtures/claude-transcript.jsonl`
- Test: `Tests/DashboardCoreTests/ClaudeTranscriptParserTests.swift`

**Interfaces:**
- Consumes: `UsageRecord`, `TokenUsage`, `SessionEvent` (Task 1)
- Produces: `enum ClaudeTranscriptParser { static func parse(line: String) -> [ClaudeTranscriptLine] }` (vuoto = riga ignorata; una riga può dare sia usage che activity) con `enum ClaudeTranscriptLine { case usage(UsageRecord), activity(SessionEvent) }`

Formato reale (riga `type == "assistant"`): `message.id`, `message.usage.{input_tokens, cache_creation_input_tokens, cache_read_input_tokens, output_tokens, output_tokens_details.thinking_tokens}`, `timestamp` ISO8601 con millisecondi, `sessionId`, `cwd`. `UsageRecord.id = "claude:" + message.id`. `project` = ultimo componente di `cwd`. Righe `assistant` con un blocco `tool_use` producono anche `.activity(.toolStarted(name))` — l'attività serve come "ultima azione" e come fallback "working" se gli hook non sono installati.

Fixture: copia 6–8 righe anonimizzate da una trascrizione reale, incluse **due righe con lo stesso `message.id`** (testo + tool_use), una riga `user`, una riga malformata.

- [ ] **Step 1: Test che falliscono**
```swift
@Test func parsesAssistantUsage()        // id "claude:msg_…", tokens.effectiveTotal atteso, project "chat.anomaleet.com"
@Test func duplicateMessageLinesShareId() // le due righe dello stesso messaggio → stesso UsageRecord.id
@Test func ignoresUserAndMalformedLines() // parse(...) vuoto, nessun crash
@Test func toolUseLineYieldsActivity()    // .activity con kind .toolStarted("Bash")
```
- [ ] **Step 2:** `swift test --filter ClaudeTranscriptParserTests` → FAIL.
- [ ] **Step 3:** Implementa con `JSONDecoder` su struct `Decodable` private; date con `ISO8601DateFormatter` `[.withInternetDateTime, .withFractionalSeconds]`.
- [ ] **Step 4:** test → PASS.
- [ ] **Step 5: Commit** `feat: parse Claude Code transcripts`

---

### Task 3: Parser rollout Codex

**Files:**
- Create: `Sources/DashboardCore/Parsing/CodexRolloutParser.swift`, `Tests/DashboardCoreTests/Fixtures/codex-rollout.jsonl`
- Test: `Tests/DashboardCoreTests/CodexRolloutParserTests.swift`

**Interfaces:**
- Consumes: Task 1 types
- Produces: `struct CodexRolloutParser { var sessionId: String?; var project: String?; mutating func parse(line: String) -> [CodexRolloutLine] }` con `enum CodexRolloutLine { case usage(UsageRecord), limits(ProviderLimits), activity(SessionEvent) }`. Stateful perché `session_meta` (prima riga) fornisce `session_id` e `cwd` per le righe successive.

Formato reale:
- `{"type":"session_meta","payload":{"session_id":…,"cwd":…}}`
- `{"type":"event_msg","ordinal":N,"timestamp":…,"payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens","cached_input_tokens","output_tokens","reasoning_output_tokens"}},"rate_limits":{"primary":{"used_percent","window_minutes":300,"resets_at":<epoch s>},"secondary":{… 10080 …}}}}`
- `payload.type == "task_started"` → `.activity(.promptSubmitted)`; `"task_complete"` → `.activity(.stopped)`.

Mappatura token: `input = input_tokens − cached_input_tokens`, `cacheRead = cached_input_tokens`, `cacheCreation = 0`, `output = output_tokens`, `reasoning = reasoning_output_tokens`. `UsageRecord.id = "codex:" + sessionId + ":" + ordinal`. Finestra con `window_minutes == 300` → `fiveHour`, `== 10080` → `weekly` (non affidarti a primary/secondary). `info` può essere `null`: allora solo `.limits`.

- [ ] **Step 1: Test che falliscono**
```swift
@Test func tokenCountYieldsUsageWithCachedSubtracted() // input 42463, cached 13312, output 277 → effectiveTotal 29428
@Test func tokenCountYieldsLimitsByWindowMinutes()     // fiveHour.usedPercent 1.0, resetsAt 1796733705; weekly 10080
@Test func taskEventsYieldActivity()                   // task_started → promptSubmitted, task_complete → stopped
@Test func linesBeforeSessionMetaAreIgnored()
```
- [ ] **Step 2:** FAIL. **Step 3:** implementa. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat: parse Codex rollouts`

---

### Task 4: Lettura incrementale JSONL

**Files:**
- Create: `Sources/DashboardCore/Ingestion/JSONLTailReader.swift`
- Test: `Tests/DashboardCoreTests/JSONLTailReaderTests.swift`

**Interfaces:**
- Produces: `enum JSONLTailReader { static func readNewLines(at url: URL, from offset: UInt64) throws -> (lines: [String], newOffset: UInt64) }`

Regole: legge da `offset` a fine file; restituisce solo righe terminate da `\n`; `newOffset` punta al primo byte dopo l'ultima `\n` (riga incompleta riletta la volta dopo). Se `offset > fileSize` (file troncato/ricreato) riparte da 0.

- [ ] **Step 1: Test che falliscono** (file in `FileManager.default.temporaryDirectory`)
```swift
@Test func returnsCompleteLinesAndOffset()
@Test func partialLastLineIsDeferredThenRead() // scrivi "a\nb", poi append "c\n" → 1° giro ["a"], 2° giro ["bc"]
@Test func truncatedFileRestartsFromZero()
```
- [ ] **Step 2:** FAIL. **Step 3:** implementa con `FileHandle.seek(toOffset:)` + `readToEnd()`. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat: incremental JSONL reader`

---

### Task 5: Archivio SQLite

**Files:**
- Create: `Sources/DashboardCore/Storage/UsageStore.swift`
- Test: `Tests/DashboardCoreTests/UsageStoreTests.swift`

**Interfaces:**
- Consumes: Task 1 types
- Produces: `final class UsageStore` (accesso seriale su una coda interna, `@unchecked Sendable`):
  - `init(databaseURL: URL) throws` (crea schema; `":memory:"` nei test via `init(inMemory: ())`)
  - `func insert(_ records: [UsageRecord]) throws` — `INSERT OR IGNORE` su `id`
  - `func offset(for path: String) throws -> UInt64` / `func setOffset(_: UInt64, for path: String) throws`
  - `func saveLimits(_: ProviderLimits) throws` / `func latestLimits(for: Provider) throws -> ProviderLimits?`
  - `func dailyEffectiveTokens(days: Int, endingAt now: Date, calendar: Calendar) throws -> [DailyTokens]` — esattamente `days` elementi, giorni senza dati a 0, ordine cronologico
  - `func effectiveTokens(provider: Provider, since: Date) throws -> Int`
  - `func topProjects(on day: Date, calendar: Calendar, limit: Int) throws -> [ProjectShare]`

Schema: `usage(id TEXT PRIMARY KEY, provider TEXT, session_id TEXT, project TEXT, ts REAL, input INT, cache_creation INT, cache_read INT, output INT, reasoning INT)` + indice su `ts`; `file_offsets(path TEXT PRIMARY KEY, offset INT)`; `limits(provider TEXT PRIMARY KEY, json TEXT, observed_at REAL)`. Aggregazione per giorno fatta in Swift con `calendar.startOfDay` (non in SQL), così fuso e ora legale li gestisce `Calendar`.

- [ ] **Step 1: Test che falliscono**
```swift
@Test func insertingSameIdTwiceStoresOnce()
@Test func dailyTokensFillsMissingDaysWithZero()     // 14 elementi
@Test func dayBoundaryUsesLocalCalendar()            // TimeZone "Europe/Rome": 23:30 e 00:30 locali → giorni diversi
@Test func dstDayIsSingleBucket()                    // 29 mar 2026: record alle 01:30 e 03:30 locali → stesso giorno
@Test func topProjectsFractionsSumToAtMostOne()
@Test func offsetsAndLimitsRoundTrip()
```
- [ ] **Step 2:** FAIL. **Step 3:** implementa con l'API C `sqlite3_*`, statement preparati, errori lanciati come `UsageStoreError` con messaggio di `sqlite3_errmsg`. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat: SQLite usage store`

---

### Task 6: Hook helper e integrazione Claude Code

**Files:**
- Create: `Sources/DashboardCore/Parsing/HookEventParser.swift`, `Sources/DashboardCore/Parsing/ClaudeLimitsParser.swift`, `Sources/DashboardCore/Integration/ClaudeSettingsPatcher.swift`, `Tests/DashboardCoreTests/Fixtures/hook-events.jsonl`, `Tests/DashboardCoreTests/Fixtures/statusline-input.json`
- Modify: `Sources/edge-dashboard-hook/main.swift`
- Test: `HookEventParserTests.swift`, `ClaudeLimitsParserTests.swift`, `ClaudeSettingsPatcherTests.swift`, `HookCommandTests.swift` (esegue il binario compilato via `Process`)

**Interfaces:**
- Produces:
  - `enum HookEventParser { static func parse(line: String) -> SessionEvent? }` — riga del file `hook-events.jsonl` = `{"ts":<epoch s>,"event":"<HookEventName>","payload":<stdin originale>}`. Mappa: `UserPromptSubmit`→`promptSubmitted`; `PreToolUse`→`toolStarted(payload.tool_name)`; `Notification`→`notification(reason, message)` con reason `.permission` se `payload.message` contiene "permission" (case-insensitive) altrimenti `.question`; `Stop`→`stopped`; `SessionStart`→`started`; `SessionEnd`→`ended`. `sessionId = payload.session_id`, `project` = ultimo componente di `payload.cwd`.
  - `enum ClaudeLimitsParser { static func parse(data: Data, observedAt: Date) -> ProviderLimits? }`
  - `enum ClaudeSettingsPatcher { static func install(into settings: [String: Any], hookBinary: String) -> [String: Any]; static func uninstall(from settings: [String: Any]) -> [String: Any] }`
  - CLI `edge-dashboard-hook`:
    - `hook <EventName>` — legge stdin, appende una riga a `hook-events.jsonl` (crea la cartella se manca). Sempre exit 0.
    - `statusline` — legge stdin; salva `claude-limits.json` (atomico) se contiene i limiti; esegue il comando originale (da `~/Library/Application Support/EdgeDashboard/original-statusline.json`) via `/bin/sh -c` con lo stesso stdin; stampa il suo stdout invariato. Timeout 2 s sul comando originale. Se qualsiasi passo fallisce stampa comunque ciò che ha (o niente) ed esce 0.
    - `install` / `uninstall` — legge `~/.claude/settings.json`, crea `settings.json.edge-dashboard.bak` (solo al primo install), applica il patcher, scrive con indentazione stabile.

Regole patcher: per ciascun evento `UserPromptSubmit, PreToolUse, Notification, Stop, SessionStart, SessionEnd` **aggiunge** un gruppo `{"hooks":[{"type":"command","command":"<bin> hook <Evento>","timeout":5}]}` senza toccare gruppi esistenti; idempotente (se il comando c'è già non lo duplica). `statusLine` esistente → salvato in `original-statusline.json` dal CLI e sostituito con `{"type":"command","command":"<bin> statusline"}`. `uninstall` rimuove solo i gruppi il cui comando inizia con `<bin>` e ripristina `statusLine` originale.

- [ ] **Step 1: Cattura il formato reale dei limiti Claude.** Costruisci il binario, poi **mostra a Mauro** la modifica a `~/.claude/settings.json` (diff) e solo dopo il suo ok esegui `install`. Apri una sessione Claude Code da terminale e una dal tab Code dell'app desktop; copia lo stdin ricevuto dalla status line (log temporaneo del CLI, rimosso subito dopo) in `Fixtures/statusline-input.json`, togliendo dati personali. Annota nel commit se la status line scatta anche nell'app desktop. Se lo stdin non contiene limiti, `ClaudeLimitsParser` ritorna sempre `nil` e la UI mostrerà "n/d" (Spec §7b).
- [ ] **Step 2: Test che falliscono**
```swift
@Test func mapsAllHookEvents()                       // una riga per evento nella fixture
@Test func notificationPermissionVsQuestion()
@Test func parsesCapturedStatusLineLimits()          // valori della fixture reale (o nil se non presenti)
@Test func installAddsHooksWithoutTouchingExisting() // settings con un hook PreToolUse altrui → entrambi presenti
@Test func installIsIdempotent()
@Test func uninstallRestoresOriginal()               // install ∘ uninstall == settings iniziali
@Test func hookExitsZeroWhenDataDirUnwritable()      // dataDir puntata a percorso non scrivibile via env EDGE_DASHBOARD_DATA_DIR
@Test func statuslineOutputMatchesOriginalCommand()  // comando originale "echo hello" → stdout "hello\n" anche se il salvataggio limiti fallisce
```
- [ ] **Step 3:** FAIL. **Step 4:** implementa. La cartella dati è sovrascrivibile con la variabile d'ambiente `EDGE_DASHBOARD_DATA_DIR` (solo per i test), letta in un unico punto (`SourcePaths`). **Step 5:** PASS.
- [ ] **Step 6: Commit** `feat: Claude Code hook helper and settings patcher`

---

### Task 7: Macchina a stati delle sessioni

**Files:**
- Create: `Sources/DashboardCore/State/SessionStateMachine.swift`
- Test: `Tests/DashboardCoreTests/SessionStateMachineTests.swift`

**Interfaces:**
- Consumes: `SessionEvent`, `SessionSnapshot`, `AppConstants`
- Produces: `struct SessionStateMachine { mutating func apply(_ event: SessionEvent); func snapshots(at now: Date) -> [SessionSnapshot] }`

Regole (Spec §7): `promptSubmitted`/`toolStarted`/`started` → `working(since: event.ts)`; `notification(r)` → `waiting(r)`; `stopped` → `waiting(.finished)`; `ended` → rimossa. In `snapshots(at:)`: `waiting(.finished)` più vecchio di `finishedWaitExpiry` → `idle`; `working` senza eventi da `workingIdleExpiry` → `idle`; `waiting(.permission|.question)` invariato per sempre; `idle` più vecchie di `recentSessionWindow` escluse. `lastAction` = nome dell'ultimo tool o messaggio di notifica. Ordine: waiting (più vecchia prima), working (più recente prima), idle (più recente prima). Eventi fuori ordine (timestamp più vecchio dell'ultimo applicato) ignorati per quella sessione.

- [ ] **Step 1: Test che falliscono**
```swift
@Test func permissionWaitNeverExpires()          // now = +3 giorni → ancora waiting(.permission)
@Test func finishedWaitBecomesIdleAfterTwoHours() // +1h59m waiting, +2h01m idle
@Test func silentWorkingBecomesIdleAfterTenMinutes()
@Test func sessionEndRemovesSession()
@Test func orderingWaitingThenWorkingThenIdle()
@Test func outOfOrderEventIsIgnored()
```
- [ ] **Step 2:** FAIL. **Step 3:** implementa. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat: session state machine`

---

### Task 8: Costruzione dello stato dashboard

**Files:**
- Create: `Sources/DashboardCore/State/DashboardStateBuilder.swift`
- Test: `Tests/DashboardCoreTests/DashboardStateBuilderTests.swift`

**Interfaces:**
- Consumes: `UsageStore` (Task 5), `SessionStateMachine` (Task 7), tipi Task 1
- Produces: `struct DashboardStateBuilder { let store: UsageStore; let calendar: Calendar; func build(sessions: [SessionSnapshot], now: Date) throws -> DashboardState }` e la funzione pura `static func display(for window: LimitWindow?, provider: Provider, recentEffectiveTokens: Int, now: Date) -> LimitDisplay`

Regole limiti: finestra presente e `resetsAt > now` → `.official`; presente ma `resetsAt <= now` → `.resetSinceObserved`; assente → `.unavailable(recentEffectiveTokens)` dove per la 5h si passano i token effettivi delle ultime 5 h e per la settimanale quelli degli ultimi 7 giorni.

- [ ] **Step 1: Test che falliscono**
```swift
@Test func officialLimitShownWhenFresh()
@Test func pastResetShowsResetSinceObserved()
@Test func missingClaudeLimitsShowUnavailableWithRecentTokens() // store con 3 record nelle ultime 5h
@Test func buildCountsWaitingAndWorking()
@Test func buildHasFourteenDailyBucketsAndTodayTotal()
```
- [ ] **Step 2:** FAIL. **Step 3:** implementa. **Step 4:** PASS.
- [ ] **Step 5: Commit** `feat: dashboard state builder`

---

### Task 9: Servizio di ingestione

**Files:**
- Create: `Sources/DashboardCore/Ingestion/IngestionService.swift`
- Test: `Tests/DashboardCoreTests/IngestionServiceTests.swift`

**Interfaces:**
- Consumes: parser (Task 2, 3, 6), `JSONLTailReader` (Task 4), `UsageStore` (Task 5), `SessionStateMachine` (Task 7), `SourcePaths`
- Produces: `final class IngestionService { init(paths: SourcePaths, store: UsageStore); func ingestAll() throws -> [SessionEvent] }` — scorre tutti i file sotto le due cartelle fonti + `hook-events.jsonl` + `claude-limits.json`, legge solo il nuovo (offset in `UsageStore`), salva usage/limiti, restituisce i nuovi `SessionEvent` (da hook, da attività Claude, da attività Codex) ordinati per timestamp.

Note: un `CodexRolloutParser` per file; alla prima lettura di un file a offset > 0 rileggi la riga `session_meta` (prima riga) per ricostruire `sessionId`/`project`. Alla prima esecuzione (archivio vuoto) l'ingestione di tutti i log storici deve finire in tempi ragionevoli: transazione unica per file.

- [ ] **Step 1: Test che falliscono** (cartelle temporanee con le fixture)
```swift
@Test func ingestingTwiceDoesNotDuplicate()      // stesso totale token dopo 2 chiamate
@Test func appendedLinesArePickedUp()
@Test func codexFileResumedMidwayKeepsSession()  // nuova istanza del servizio, stesso store
@Test func returnsHookEventsInTimestampOrder()
```
- [ ] **Step 2:** FAIL. **Step 3:** implementa. **Step 4:** PASS.
- [ ] **Step 5: Prova sui dati veri:** test `@Test(.disabled("manual")) func ingestRealLogs()` che usa `SourcePaths.standard` con un database temporaneo e stampa tempo di prima ingestione, `todayTotal`, numero sessioni recenti. Eseguilo abilitandolo localmente, confronta a occhio con l'attività reale, annota il tempo nel commit.
- [ ] **Step 6: Commit** `feat: ingestion service`

---

### Task 10: Interfaccia SwiftUI (tre colonne)

**Files:**
- Create: `Sources/EdgeDashboard/Constants/Theme.swift`, `Sources/EdgeDashboard/Views/*.swift`

**Interfaces:**
- Consumes: `DashboardState` (Task 1/8)
- Produces: `struct DashboardView: View { let state: DashboardState; let now: Date }` — solo presentazione, nessuna logica di calcolo (formattazione in `DashboardCore/Formatting/Formatters.swift`: `DurationFormatter.short(_ interval: TimeInterval) -> String` → "6m", "1h 48m"; `TokenFormatter.compact(_ value: Int) -> String`; test in `FormattersTests.swift`).

Layout dal mockup A, a 2560×720 punti logici: colonne 24% / flessibile / 30%, padding 36, gap 30. Limiti: `LimitRing` (diametro 130) per la 5h, barra per la settimanale; `.official` → "62%", `.resetSinceObserved` → "~0%", `.unavailable` → "n/d" + "1,2M tok ultime 5h". Sessioni: righe alte ~64, evidenza arancio per waiting con "da 6m", massimo righe che entrano, poi "+N altre". Statistiche: barre impilate 14 giorni (Swift Charts), "Oggi 4,1M", top progetti in %. Numeri grandi formattati con locale it ("4,1M"). Sfondo `#0B0D10`. Nessuna animazione continua (CPU).

Adattamento (Spec §5): in `DashboardCore/Types/Layout.swift`
`enum LayoutMode: Equatable { case wide, medium, narrow }` e
`struct LayoutMetrics: Equatable { let mode: LayoutMode; let scale: CGFloat; static func make(for size: CGSize) -> LayoutMetrics }`.
`scale = clamp(min(width / 2560, height / 720), 0.6, 1.6)`; soglie `wideAspectRatio = 2.2`, `mediumMinWidth = 900`, limiti scala in `AppConstants`. `DashboardView` legge la dimensione con `GeometryReader`, calcola `LayoutMetrics` e sceglie `ThreeColumnLayout` / `TwoColumnLayout` / `SingleColumnLayout`, che riusano le stesse `LimitsColumn`, `SessionsColumn`, `StatsColumn` (nessuna duplicazione: le colonne ricevono `scale`). In una colonna, le sessioni si dividono in due blocchi: in attesa in cima, al lavoro dopo i limiti — `SessionsColumn` accetta un filtro di stato.

- [ ] **Step 1:** Test di `DurationFormatter`, di `TokenFormatter.compact(_:) -> String` (4_100_000 → "4,1M", 950 → "950") e di `LayoutMetrics`:
```swift
@Test func edgeSizeIsWideAtScaleOne()      // 2560×720 → .wide, scale 1.0
@Test func halfEdgeIsWideAtMinScaleClamp()  // 1280×360 → .wide, scale 0.6 (clamp da 0.5)
@Test func squareishWindowIsMedium()       // 1200×900 → .medium
@Test func smallWindowIsNarrow()           // 600×900 → .narrow
@Test func hugeWindowClampsScale()         // 5120×1440 → .wide, scale 1.6
```
→ FAIL → implementa → PASS.
- [ ] **Step 2:** Implementa le viste con `PreviewData.sample` (stessi dati finti del mockup).
- [ ] **Step 3: Verifica visiva:** genera PNG con `ImageRenderer(content: DashboardView(state: .sample, now: …))` da un comando di debug (`EdgeDashboard --render-preview <dir>`) alle misure 2560×720, 1280×360, 1440×900, 600×900; aprili e confronta il primo con `docs/mockups/layout-options.html` opzione A. In tutti: testo leggibile, niente tagli né sovrapposizioni.
- [ ] **Step 4: Commit** `feat: three-column dashboard UI`

---

### Task 11: Shell dell'app (finestra, menu, schermo acceso, aggiornamento)

**Files:**
- Create: `Sources/EdgeDashboard/Services/{DisplayLocator,EdgeWindowController,DisplayWakeAssertion,FileWatcher,DashboardViewModel}.swift`
- Modify: `Sources/EdgeDashboard/EdgeDashboardApp.swift`

**Interfaces:**
- Consumes: `IngestionService`, `SessionStateMachine`, `DashboardStateBuilder`, `DashboardView`
- Produces:
  - `enum DisplayLocator { static func edgeScreen(in screens: [NSScreen]) -> NSScreen? }` — nome contiene `XENEON EDGE` (case-insensitive) oppure `frame.size × backingScaleFactor == 2560×720`. Logica di confronto in una funzione pura testabile in `DashboardCore`: `static func isEdge(name: String, pixelWidth: Int, pixelHeight: Int) -> Bool` (+ test).
  - `enum WindowMode: String { case edge, window }` (in `Types/Layout.swift`), preferenza salvata in `UserDefaults`.
  - `func initialWindowMode(saved: WindowMode?, isEdgeConnected: Bool) -> WindowMode` (pura, in `DashboardCore`): Edge collegato e nessuna preferenza o preferenza `.edge` → `.edge`; Edge assente → `.window`; preferenza `.window` → `.window`.
  - `EdgeWindowController` — un'unica `NSWindow`, cambia stile secondo la modalità. `.edge`: `styleMask = .borderless`, `collectionBehavior` `[.canJoinAllSpaces, .stationary]`, frame = schermo Edge. `.window`: `[.titled, .closable, .miniaturizable, .resizable]`, dimensione minima 480×320, frame salvato con `setFrameAutosaveName("EdgeDashboardWindow")`. Osserva `NSApplication.didChangeScreenParametersNotification`: in `.edge`, se l'Edge sparisce passa a `.window` (senza cambiare la preferenza salvata) e, se ricompare, torna su `.edge`; in `.window` non salta mai da sola.
  - `DisplayWakeAssertion` — `IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep…)`; `var isEnabled: Bool`; rilascio in `deinit` e all'uscita.
  - `FileWatcher` — `FSEventStream` su `~/.claude/projects`, `~/.codex/sessions`, cartella dati; callback con debounce `AppConstants.ingestDebounce`.
  - `@MainActor @Observable final class DashboardViewModel { var state: DashboardState; var now: Date }` — ingestione su un task in background, `state` aggiornato sul main; timer `clockTick` aggiorna `now` e ricalcola gli stati sessione (scadenze).
  - Menu bar (`MenuBarExtra`): "Modalità: Edge a tutto schermo / Finestra" (la prima disabilitata se l'Edge non c'è), "Schermi sempre accesi" (toggle, default on), "Aggiorna ora", "Esci". L'app non compare nel Dock (`LSUIElement`).
- [ ] **Step 1:** Test `isEdge` (nome, pixel, falso per 2560×1600 e 5120×1440) e `initialWindowMode` (le tre regole) → FAIL → implementa → PASS.
- [ ] **Step 2:** Implementa i servizi e collega l'app. Errori di ingestione: mostrati in piccolo nell'angolo della dashboard ("dati non aggiornati: …"), mai crash.
- [ ] **Step 3: Verifica manuale** (con Edge collegato): parte sull'Edge; scollega → passa a finestra, ricollega → torna sull'Edge; menu → modalità Finestra, trascinala sul G9 e ridimensionala da larga a stretta → il layout passa tre→due→una colonna; riavvia l'app → riappare nella stessa posizione; apri una sessione Claude Code e fai partire un comando che chiede permesso → riga arancio entro ~2 s; rispondi → torna verde; schermi non si spengono dopo il timeout di sistema; toggle off → si spengono. CPU a riposo < 1% in Monitoraggio Attività.
- [ ] **Step 4: Commit** `feat: app shell on Xeneon Edge`

---

### Task 12: Build, installazione, avvio al login

**Files:**
- Create: `scripts/build-app.sh`, `scripts/install.sh`, `scripts/uninstall.sh`, `resources/Info.plist`, `resources/com.maurosala.edge-dashboard.plist`, `README.md`

**Interfaces:**
- Consumes: i due eseguibili; `edge-dashboard-hook install|uninstall` (Task 6)

`build-app.sh`: `swift build -c release`, assembla `dist/EdgeDashboard.app` (eseguibile in `Contents/MacOS`, `edge-dashboard-hook` in `Contents/Resources/bin/`, `Info.plist` con `LSUIElement`), firma ad-hoc `codesign -s -`.
`install.sh`: copia in `~/Applications/`, installa e carica il LaunchAgent (`launchctl bootstrap gui/$UID`), poi **mostra il diff** di `~/.claude/settings.json` e chiede conferma prima di eseguire `edge-dashboard-hook install` con il percorso del binario dentro l'app installata.
`uninstall.sh`: `edge-dashboard-hook uninstall`, bootout LaunchAgent, rimuove l'app; chiede prima di cancellare la cartella dati (storico).
README: cosa fa, come installare/disinstallare, cosa modifica in Claude Code, dove stanno i dati.

- [ ] **Step 1:** Scrivi gli script; `shellcheck` se disponibile.
- [ ] **Step 2: Verifica:** `scripts/build-app.sh` → app creata; `install.sh` → dopo logout/login l'app parte da sola sull'Edge; `uninstall.sh` → `~/.claude/settings.json` identico al backup (`diff` vuoto), nessun processo residuo.
- [ ] **Step 3:** `swift test` completo → tutto PASS.
- [ ] **Step 4: Commit** `feat: packaging, install and login item`
