# Console agenti — Fase 4 (Claude, hook aggiuntivi) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the Detail the content of a Claude request and tell Claude's waits apart:
- async Claude Code hooks for `PermissionRequest`, `PreToolUse`, `PostToolUse` / `PostToolUseFailure` (for `AskUserQuestion` and `ExitPlanMode`), `StopFailure` and `Notification`;
- questions, plans, permission commands, notification messages and error categories shown in the Detail, kept in memory only (the notification message is still recorded in `hook-events.jsonl` too, as before);
- `edge-dashboard-hook setup` / `teardown` / `install` / `uninstall` updated, with the same diff-and-confirm flow.

**Architecture:**
- **Two channels from the relay:**
  - `hook-events.jsonl`, as today: one line per hook call, only the fields already allowed (R7). It drives the session states and survives restarts.
  - **New:** a Unix socket in the private data dir (`requests.sock`, owner-only). For the few events that carry request text, the relay sends one `RequestText` JSON object and closes. The app keeps it in memory. App not running → the relay drops it. Nothing of it touches disk.
- **DashboardCore (tested) gets:**
  - the new Claude events and their subscriptions (async, matcher);
  - an upgrade-in-place settings patcher;
  - the extended Claude mapping (`WaitReason.plan`, notification types, `StopFailure`);
  - two merger rules;
  - the request-text extractor, the socket sender and listener;
  - an in-memory `PendingRequestStore` in the engine and `DashboardState.requests`.
- **The CLI gets:** a self-deadline for every `hook` call, and the socket send after recording.
- **The app gets:** the socket listener in `AppController`, request facts in the Detail, previews.
- **What stays:** engine, SQLite, ingestion, the `claude agents` poll, Codex and Antigravity. They are extended, not replaced.

**Tech Stack:** Swift 6.4 with strict concurrency, SwiftUI with AppKit, Swift Testing, POSIX sockets (`AF_UNIX`). No new dependencies.

**Spec:**
- `docs/superpowers/specs/2026-12-08-multi-provider-console-design.md` (phase 4, relay contract, Detail);
- `docs/superpowers/specs/2026-12-08-specifica-agenti-mac.md` §5.3 (observational hooks), §5.5 (preserving configuration), §8.2 "Dettaglio della sessione".

**Probe of the installed version (2026-12-10, Mauro's Mac):**
- **Claude Code 2.1.339** at `~/.local/bin/claude` → `~/.local/share/claude/versions/2.1.339`. It was searched read-only, as bytes, with `python3 -I`. It contains:
  - `PermissionRequest`, `StopFailure`, `PostToolUseFailure`, `asyncRewake`, `"async"`;
  - `notification_type`, `permission_prompt`, `idle_prompt`, `elicitation_dialog`, `elicitation_url_dialog`, `agent_needs_input`, `agent_completed`, `auth_storage_failure`, `quota_auto_resume_fired`, `plugin_notification`;
  - `error_details`, `authentication_failed`, `billing_error`, `max_output_tokens`, `cloud_credential_error`;
  - `permission_suggestions`, `is_interrupt`, `planFilePath`, `multiSelect`, `AskUserQuestion`, `ExitPlanMode`.

  It is bundled JS, so the byte search proves the names, not the shapes. The shapes below come from the docs.
- **Docs ([hooks](https://code.claude.com/docs/en/hooks), fetched 2026-12-10):**
  - **Common stdin:** `session_id`, `prompt_id`, `transcript_path`, `cwd`, `permission_mode`, `hook_event_name`; `agent_id` / `agent_type` in subagents.
  - **`PermissionRequest`:** `tool_name`, `tool_input`, optional `permission_suggestions`, `mcp_server` for MCP tools, **no `tool_use_id`**. The matcher is the tool name. A decision exists only as `hookSpecificOutput.decision` (`behavior` allow/deny); exit 2 is not read as a decision. It runs as soon as Claude asks. `permission_prompt` is the deferred one: about 6 s later, and in canUseTool sessions (Claude Desktop) not at all if the prompt was answered first.
  - **`PreToolUse`:** `tool_name`, `tool_input`, `tool_use_id`. **`PostToolUse`:** the same plus `tool_response` and optional `duration_ms`. **`PostToolUseFailure`:** `tool_name`, `tool_input`, `tool_use_id`, `error`, optional `is_interrupt`, `duration_ms`.
  - **`AskUserQuestion` `tool_input`:** `questions[]` with `question`, `header`, `options[]` of `{label, description}`, optional `multiSelect`; optional `answers`, which Claude does not set.
  - **`ExitPlanMode` `tool_input`:** `plan` (Markdown, injected from the plan file; the model's own input is usually empty), `planFilePath`, `allowedPrompts` (deprecated).
  - **`StopFailure`:** runs instead of `Stop` when a turn ends on an API error. `error` is one of `rate_limit`, `authentication_failed`, `oauth_org_not_allowed`, `account_on_hold`, `billing_error`, `invalid_request`, `model_not_found`, `server_error`, `max_output_tokens`, `cloud_credential_error`, `unknown`. Optional `error_details` (e.g. `"429 Too Many Requests"`) and `last_assistant_message` (the rendered error). Output and exit code are ignored.
  - **`Notification`:** `message`, optional `title`, `notification_type`, one of:
    - `permission_prompt`, `idle_prompt`;
    - `auth_success`, `auth_storage_failure`;
    - `elicitation_dialog`, `elicitation_url_dialog`, `elicitation_complete`, `elicitation_response`;
    - `agent_needs_input`, `agent_completed`;
    - `quota_auto_resume_fired`, `quota_auto_resume_stale`, `quota_auto_resume_disabled`;
    - `plugin_notification`.

    It has no decision control.
  - **Async:** `"async": true` on a `type: "command"` handler. Claude continues at once and the hook gets the same stdin. Async hooks "can't block or control Claude": `decision`, `permissionDecision` and `continue` have no effect. `timeout` is not enforced once an async hook runs. `systemMessage` / `additionalContext` are delivered on the next turn. `asyncRewake` (exit 2 wakes Claude) is a different flag: never used here.
  - **Matcher:** letters, digits, `_` and `|` only → an exact list, so `AskUserQuestion|ExitPlanMode` matches exactly those two tools.
- **Recorded lines** (`hook-events.jsonl`, 7003 lines, read only). Claude sends `PreToolUse` (5580), `UserPromptSubmit`, `Stop`, `SessionStart`, `SessionEnd` and `Notification` from the desktop app. Of the 10 `Notification` lines:
  - 8 are `permission_prompt` with `message` "Claude needs your permission to use AskUserQuestion", which today show as "Attende autorizzazione" instead of a question;
  - 1 is `idle_prompt`;
  - 1 is `auth_success`, which today makes the session wait (a bug).

  `PreToolUse` with `tool_name: AskUserQuestion` arrives (8).
- **Installed `~/.claude/settings.json`** (read only): one group per event, no matcher, `{"type":"command","command":"[ -x '<bin>' ] || exit 0; exec '<bin>' hook <Event>","timeout":5}` for `Notification`, `PreToolUse`, `SessionEnd`, `SessionStart`, `Stop`, `UserPromptSubmit`; plus the status-line wrapper.
- **Request text today:** none reaches the app. The Detail shows only the tool name of a permission wait (`SessionSnapshot.requestTool`), else "Il contenuto è disponibile nell'app di origine", for every provider. The rule "request text in memory only" is new in this phase. It follows the README's titles rule ("I titoli restano in memoria, non su disco").

## Global Constraints

- **External configuration:**
  - `~/.claude/settings.json` changes only through `setup` / `teardown` (diff shown, Mauro's OK) or the legacy `install` / `uninstall` that `scripts/install.sh` / `uninstall.sh` run after their own diff and prompt.
  - Commands stay `DashboardCommandLine.guarded(hookBinary:arguments: ["hook", <Event>])` (`[ -x '<bin>' ] || exit 0; exec '<bin>' hook <Event>`), the legacy Claude form, so existing entries keep their command string.
  - Foreign entries are never altered or reordered. Teardown removes every entry of ours, whatever the event.
- **Subscriptions (exact):**

  | Event | Matcher | Async |
  |---|---|---|
  | `UserPromptSubmit`, `Stop`, `SessionStart`, `SessionEnd` | none | no (unchanged) |
  | `PreToolUse` | none (activity needs every tool) | yes |
  | `Notification` | none | yes |
  | `PermissionRequest` | none | yes |
  | `PostToolUse`, `PostToolUseFailure` | `AskUserQuestion\|ExitPlanMode` | yes |
  | `StopFailure` | none | yes |

  - Handler: `{"type":"command","command":…,"timeout":5}`, plus `"async": true` on the async rows.
  - Never `asyncRewake`, `onFailure`, `if`, `statusMessage`, nor any `type` other than `command`.
- **Permissions:**
  - The relay never decides, blocks or rewrites anything.
  - For every Claude event it prints nothing and exits 0, on every path: oversized or invalid stdin, unwritable data dir, socket missing, stale or slow, unknown event.
  - It never prints `decision`, `permissionDecision`, `updatedInput`, `updatedPermissions`, `additionalContext` or `systemMessage`.
- **Relay time limit:** every `hook` call ends by `AppConstants.hookRelayDeadline` = 2 s after start (exit 0, response already written). Async hooks get no timeout from Claude, so this is ours.
- **Payload privacy (R7, R6):**
  - `hook-events.jsonl` keeps exactly today's `ClaudeIntegrationKeys.keptPayloadFields`, with no addition.
  - Never `tool_input`, `tool_response`, `permission_suggestions`, `error`, `error_details`, `last_assistant_message`, `title`, `transcript_path`, `prompt`. (`message` is already allowed and stays as it is.)
- **Request text (new rule, binding):**
  - Questions, options, plans, tool-input summaries and failure details exist only in the relay's memory, on the socket and in the app's memory (`PendingRequestStore`, `DashboardState.requests`).
  - They never go to `hook-events.jsonl`, `sessions.json`, `claude-agents.json`, SQLite, any other file, stderr or the app log. Errors name an operation and an errno, never content.
  - **Exception: the notification message.** It also travels on the socket, but `message` is one of `keptPayloadFields`, so `hook-events.jsonl` still records it on the `Notification` line, as before this phase (MCP elicitation messages included). Unchanged on purpose: the mapping reads it (`permission_prompt` tool names, legacy notifications without a type). Correction from the final review.
  - `PendingRequestStore` is not `Codable`. `RequestText` is `Codable` only for the socket.
- **Socket:**
  - Path `<dataDir>/requests.sock` (`AppConstants.requestSocketFileName`). Created by the app, mode `0600`. Peers must have the app's uid (`getpeereid`).
  - One JSON object per connection, at most `AppConstants.requestTextMessageLimit` = 65 536 bytes; larger or undecodable → dropped.
  - The sender gives up after `AppConstants.requestSendTimeout` = 0.25 s.
  - A path over 103 bytes is `pathTooLong`: no listener, the relay skips the send. The Detail falls back as today.
- **Text bounds (`RequestTextLimits`):**
  - questions: at most 4, at most 6 options each;
  - characters: header 60, question 400, option label 120, plan 4 000, tool-input summary 600, notification message 300, failure details 200.

  Longer → cut, with "…" appended. Single-line fields (header, labels, message) have newlines replaced by spaces.
- **Copy (Italian, exact):**
  - `waitReason(.plan)`: "propone un piano";
  - facts: "Domanda", "Opzioni", "Più risposte possibili", "Piano proposto", "Comando" (tool `Bash`), "Richiesta" (other tools), "Messaggio", "Errore";
  - `StopFailureKind` labels:

    | `error` | Label |
    |---|---|
    | `rate_limit` | "Limite di utilizzo raggiunto" |
    | `authentication_failed` | "Autenticazione non riuscita" |
    | `oauth_org_not_allowed` | "Organizzazione non autorizzata" |
    | `account_on_hold` | "Account sospeso" |
    | `billing_error` | "Problema di fatturazione" |
    | `invalid_request` | "Richiesta non valida" |
    | `model_not_found` | "Modello non trovato" |
    | `server_error` | "Errore del server" |
    | `max_output_tokens` | "Risposta troppo lunga" |
    | `cloud_credential_error` | "Credenziali cloud non valide" |
    | `unknown` and any unknown value | "Errore sconosciuto" |

  - "Il contenuto è disponibile nell'app di origine" stays the fallback.
- **Ruling P4-1:** an `ExitPlanMode` wait is `WaitReason.plan`, `isApproval == true` → "Attende autorizzazione" (the user approves a plan). One line to flip if Mauro prefers "Attende risposta".
- **Phase 1–3 rules still binding:**
  - session states and colours, "Risposta pronta", precedence rules;
  - R3/R4 card rules, R5, R6, R7;
  - R11: subagent events never end a main wait, nor clear its request text;
  - R12;
  - the `claude agents` merge rules (extended only as Task 2 says).
- **Parallel work:** a quota-card change runs on the same branch. Do not touch `Quota*.swift`, `SessionsZone.swift`, `DashboardView.swift` or `PreviewData.swift`; previews go in `PreviewSessions.swift`. A task that finds it must touch one of them stops and reports.
- **Dev standards:** constants in `Constants/`, types in `Types/`, errors in `Errors/`, no magic values, small files, pure rules in Core with tests, the app target has no tests.
- **Safety for implementers:**
  - Never write `~/.claude`, `~/.codex`, `~/.gemini`, `~/Applications`, `/Applications`, `~/Library/LaunchAgents` or `~/Library/Application Support/EdgeDashboard`.
  - Never run `claude`, `codex` or `agy`. Never run `scripts/install.sh` / `uninstall.sh`, `launchctl`, brew or the `dist/` app. Never write any defaults domain.
  - Manual CLI runs set `EDGE_DASHBOARD_DATA_DIR`, `EDGE_DASHBOARD_CLAUDE_SETTINGS`, `EDGE_DASHBOARD_CODEX_HOOKS` and `EDGE_DASHBOARD_ANTIGRAVITY_HOOKS` to scratch paths.
  - Socket tests use a short directory made with `mkdtemp("/tmp/edr-XXXXXX")` (test helper `ShortTempDirectory`) and remove it.
- **Commits:** every message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. **The relay must never decide or block a permission.** `hook PermissionRequest` prints nothing and exits 0 in each of these cases:
   - 2 MiB stdin;
   - invalid JSON;
   - unwritable data dir;
   - no socket;
   - a listener that accepts and never reads;
   - stdin that never closes (deadline).

   Test `permissionRequestNeverDecides` (Task 4).
2. **Request text reaching disk or logs.** A marker string in questions, plan, command and error details:
   - is absent from every file in the data dir and from stderr after the relay runs (Task 4, `requestTextNeverReachesDiskOrStderr`);
   - is absent after engine ingest and saves (Task 5, `requestTextIsNeverSaved`).
3. **Mauro's real settings shape:** the 6 sync entries plus a foreign `PreToolUse` `Bash` group. The upgrade happens in place:
   - `PreToolUse` and `Notification` become async;
   - 4 events are added;
   - no duplicate, foreign group byte-equal and in place;
   - teardown removes all 10.

   Test `phaseOneInstallUpgradesInPlace` (Task 1).
4. **Notifications that are not waits, and `AskUserQuestion` reported as a permission prompt.**
   - `auth_success`, `agent_completed`, `quota_*` and `plugin_notification` change nothing.
   - "…permission to use AskUserQuestion" is a question, never "Attende autorizzazione", also when `claude agents` says `permission prompt`.

   Tests `recordedNotificationsMapAsExpected` (on the recorded-shape fixture) and `hookQuestionBeatsAgentsPermission` (Task 2).
5. **App not running, stale socket file, second app instance, path too long.**
   - The relay drops the text within 0.25 s.
   - A restarted app takes over a stale file, but never a live socket.
   - The Detail falls back to "Il contenuto è disponibile nell'app di origine".

   Tests in Task 4.

---

### Task 1: Core + CLI — Claude subscriptions, async handlers, upgrade-in-place setup

**Files:**
- Create `Sources/DashboardCore/Constants/ClaudeHookKeys.swift`:
  - tool names `askUserQuestion`, `exitPlanMode`, `requestTools`;
  - `requestToolsMatcher = "AskUserQuestion|ExitPlanMode"`;
  - handler keys `matcher`, `async`.
- Modify:
  - `Types/ClaudeIntegration.swift`:
    - `ClaudeHookEvent` gains `permissionRequest = "PermissionRequest"`, `postToolUse = "PostToolUse"`, `postToolUseFailure = "PostToolUseFailure"`, `stopFailure = "StopFailure"`;
    - `public struct ClaudeHookSubscription: Equatable, Sendable { public let matcher: String?; public let isAsync: Bool }`;
    - `extension ClaudeHookEvent { public var subscription: ClaudeHookSubscription }` per the Global Constraints table.
  - `Integration/ClaudeSettingsPatcher.swift`:
    - `install` builds each event's group from its subscription: `{"matcher"?: m, "hooks": [handler]}`, no `matcher` key when nil;
    - it removes every entry of ours whose group matcher and handler are not exactly the wanted ones, then appends the wanted group when no identical one is present.

    `removingHooks(from:where:)` and `commands(in:)` keep their signatures (Codex uses them). Add a helper whose predicate sees the group matcher and the whole handler.
  - `HookEventParser`: the four new cases parse to nil until Task 2. `claudeKind` returns an optional so the switch stays exhaustive. `HookEventRecorder`: no change.
  - `README.md` "Cosa modifica in Claude Code": the 10 events, which are async and why (they never slow Claude down; they cannot decide anything), the matcher, the self-deadline.
  - Tests: `ClaudeSettingsPatcherTests`, `HookCommandTests`, `HookInvocationTests`.

**Interfaces:**
- Produces:
  - `ClaudeHookEvent.allCases` (10, in the table's order);
  - `ClaudeHookEvent.subscription`;
  - `ClaudeHookKeys.askUserQuestion`, `.exitPlanMode`, `.requestTools: Set<String>`, `.requestToolsMatcher`.

- [ ] **Step 1: Write the failing tests.**
  - `installSubscribesTenEventsWithAsyncAndMatchers`: from `{}`:
    - every `ClaudeHookEvent` has exactly one group of ours;
    - `PostToolUse` / `PostToolUseFailure` have `matcher == "AskUserQuestion|ExitPlanMode"`, the others none;
    - `async == true` exactly on `PreToolUse`, `Notification`, `PermissionRequest`, `PostToolUse`, `PostToolUseFailure`, `StopFailure`;
    - every handler has `timeout == 5`.
  - `handlersCarryNoDecisionOrRewakeKeys`: each handler's keys ⊆ `{type, command, timeout, async}`.
  - `phaseOneInstallUpgradesInPlace`: a settings object shaped like Mauro's (6 sync groups, no matcher, guarded `hook <Event>` commands, the status-line wrapper) plus a foreign `PreToolUse` group `{"matcher":"Bash","hooks":[{"type":"command","command":"./lint.sh"}]}`. After `install`:
    - the foreign group is equal and at index 0;
    - `UserPromptSubmit`, `Stop`, `SessionStart`, `SessionEnd` groups are equal to before;
    - `PreToolUse` and `Notification` have one handler of ours, now async;
    - 4 new events exist.
  - `installIsIdempotent`: `install(install(x)) == install(x)`.
  - `staleBinaryPathIsReplacedOnNewEvents`.
  - `uninstallRemovesAllTenEventsAndKeepsForeign`.
  - `HookCommandTests.setupDryRunShowsAsyncUpgrade`: `EDGE_DASHBOARD_CLAUDE_SETTINGS` = scratch copy of the phase-one shape, `setup --only claude --dry-run`. Stdout has `"async" : true` and `"PermissionRequest"`; the file is unchanged.
  - `HookInvocationTests.newClaudeEventsPrintNothing`: `hook PermissionRequest`, `hook StopFailure` → Claude, empty response.
- [ ] **Step 2: Run** `swift build`, then `swift test --filter "ClaudeSettingsPatcherTests|HookCommandTests|HookInvocationTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green, the Codex and Antigravity patcher tests unchanged.
- [ ] **Step 5: Commit**: `feat(claude): async hooks for permissions, questions, plans and failures`.

---

### Task 2: Core — Claude mapping, plan waits, notification types, merger rules

**Files:**
- Create `Tests/DashboardCoreTests/Fixtures/claude/hook-lines-2.1.339.jsonl`, in the recorded line shape, placeholder ids and paths (`/Users/example/dev/project-a`):
  - the 3 notification shapes seen on the Mac: `permission_prompt` "Claude needs your permission to use AskUserQuestion", `idle_prompt` "Claude is waiting for your input", `auth_success` "Claude Code login successful";
  - `PreToolUse` `AskUserQuestion`;
  - doc-derived lines: `PermissionRequest` (`Bash`, `AskUserQuestion`, `ExitPlanMode`), `PostToolUse` `AskUserQuestion`, `PostToolUseFailure` `ExitPlanMode`, `StopFailure`, `Notification` `elicitation_dialog` and `agent_completed`.

  Payloads hold only kept fields.
- Modify:
  - `Types/Sessions.swift`: `WaitReason.plan` (raw `"plan"`); `isApproval` true for `.permission`, `.sandbox`, `.plan` (Ruling P4-1);
  - `Constants/ClaudeHookKeys.swift`: the notification types of the table below;
  - `Parsing/HookEventParser.swift`: the Claude mapping below;
  - `State/ClaudeSessionMerger.swift`: `hookStateWins` gains two rules:
    - `(.waiting(.question | .plan), .waiting(.permission))` → hooks win (state and `since`);
    - `(.failed, .idle)` while the process lives → hooks win, like `(.ready, .idle)`;
  - `EdgeDashboard/Constants/CopyConsole.swift`: `waitReason(.plan)` (the exhaustive switch needs it);
  - Tests: `HookEventParserTests`, `SessionStateMachineTests`, `ClaudeSessionMergerTests`, `SessionStateDecodingTests`.

**Interfaces:**
- Consumes: Task 1 events and tool names.
- Produces the mapping (`HookEventParser`, Claude):

  | Event | Condition | `SessionEvent.Kind` |
  |---|---|---|
  | `PreToolUse`, `PermissionRequest` | `tool_name == AskUserQuestion` | `.notification(.question)` |
  | `PreToolUse`, `PermissionRequest` | `tool_name == ExitPlanMode` | `.notification(.plan)` |
  | `PreToolUse` | other tool | `.toolStarted(name)` (as today) |
  | `PermissionRequest` | other tool | `.notification(.permission)` |
  | `PostToolUse`, `PostToolUseFailure` | `AskUserQuestion` / `ExitPlanMode` | `.promptSubmitted` (working, last action unchanged) |
  | `PostToolUse`, `PostToolUseFailure` | other tool | `.toolStarted(name)` |
  | `Notification` `permission_prompt` | `message` contains `AskUserQuestion` / `ExitPlanMode` / neither | `.question` / `.plan` / `.permission` |
  | `Notification` `idle_prompt`, `agent_needs_input` | — | `.notification(.question)` |
  | `Notification` `elicitation_dialog`, `elicitation_url_dialog` | — | `.notification(.dialog)` |
  | `Notification` any other type, known or not | — | nil (ignored) |
  | `Notification` without `notification_type` | legacy | `message` contains "permission" → `.permission`, else `.question` (as today) |
  | `StopFailure` | — | `.failed` |
  | the rest | — | unchanged |

- [ ] **Step 1: Write the failing tests.**
  - `claudeMappingTable`: one assertion per row, on the fixture lines.
  - `recordedNotificationsMapAsExpected`:
    - the AskUserQuestion `permission_prompt` → `.question`;
    - `idle_prompt` after `Stop` leaves `ready`;
    - `auth_success` and `agent_completed` → nil, and the session state is unchanged.
  - `questionWaitThenAnswered`: `PreToolUse AskUserQuestion` → `waiting(.question)`; `PermissionRequest AskUserQuestion` keeps `since`; `PostToolUse AskUserQuestion` → `working`, `lastAction` still the tool before.
  - `planWaitIsApproval`: `.plan` → `statusKind == .awaitingApproval`; `PostToolUseFailure ExitPlanMode` → `working`.
  - `stopFailureFails`: → `failed`; later `UserPromptSubmit` → `working`.
  - `subagentPermissionRequestDoesNotEndMainWait` (R11 on the new events).
  - `planWaitRoundTrips`: `SessionStateMachine` with a plan wait encodes and decodes.
  - Merger:
    - `hookQuestionBeatsAgentsPermission`;
    - `hookFailedBeatsAgentsIdleWhileAlive`;
    - `agentsIdleWinsOverFailedOnceProcessEnded`.
- [ ] **Step 2: Run** `swift test --filter "HookEventParserTests|SessionStateMachineTests|ClaudeSessionMergerTests|SessionStateDecodingTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** Tool and notification names are compared exactly; the message check is `contains` on the tool name.
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 5: Commit**: `feat(claude): questions, plans and API failures from the new hooks`.

---

### Task 3: Core — request text extraction and the in-memory store

**Files:**
- Create:
  - `Sources/DashboardCore/Types/RequestText.swift`: `RequestText`, `RequestQuestion`, `StopFailureKind`;
  - `Sources/DashboardCore/Constants/RequestTextLimits.swift`: the Global Constraints bounds, the `tool_input` summary keys and the `…` suffix;
  - `Sources/DashboardCore/Parsing/ClaudeRequestExtractor.swift`;
  - `Sources/DashboardCore/State/PendingRequestStore.swift`;
  - `Tests/DashboardCoreTests/ClaudeRequestExtractorTests.swift`, `PendingRequestStoreTests.swift`;
  - fixtures `Tests/DashboardCoreTests/Fixtures/claude/hook-stdin/`: `pre-tool-ask-user-question.json` (two questions, one `multiSelect`), `permission-request-bash.json`, `permission-request-exit-plan-mode.json`, `notification-elicitation.json`, `stop-failure-rate-limit.json`. Doc-derived; placeholder ids.
- Modify: `AppConstants`: `pendingRequestCap = 64`.

**Interfaces:**
- Produces:
  - Types:
    ```swift
    public struct RequestText: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable { case question, plan, permission, notification, failure }
        public let provider: Provider
        public let sessionId: String
        public let observedAt: Date
        public let kind: Kind
        public let toolName: String?
        public let questions: [RequestQuestion]   // .question only
        public let text: String?                  // plan, tool-input summary, message, failure details
        public let failure: StopFailureKind?      // .failure only
        public var sessionKey: SessionSnapshot.ID { get }   // "<provider>:<sessionId>"
    }
    public struct RequestQuestion: Codable, Equatable, Sendable {
        public let header: String?; public let question: String; public let options: [String]; public let multiSelect: Bool
    }
    public enum StopFailureKind: String, Codable, Sendable, CaseIterable { … }
    ```
    `StopFailureKind` has the 11 documented values; an unknown raw value decodes as `.unknown`.
  - `enum ClaudeRequestExtractor { static func request(event: String, stdin: Data, now: Date) -> RequestText? }`:
    - **question:** `PreToolUse` / `PermissionRequest` with `AskUserQuestion` → `.question`; nil when no valid question.
    - **plan:** with `ExitPlanMode` → `.plan`, from `tool_input.plan`.
    - **permission:** `PermissionRequest`, other tools → `.permission`, `toolName` set. `text` = the first non-empty string of `tool_input` among `command`, `file_path`, `notebook_path`, `path`, `url`, `pattern`, `query`, else nil.
    - **notification:** `Notification` of type `permission_prompt`, `elicitation_dialog`, `elicitation_url_dialog`, `agent_needs_input` or no type → `.notification` with `message`.
    - **failure:** `StopFailure` → `.failure` with `failure` and `error_details`.
    - **nil:** every other event; stdin over `hookStdinLimit`, not an object, or without `session_id`.
  - `public struct PendingRequestStore: Equatable, Sendable` (never `Codable`):
    - `insert(_:)`:
      - dropped when `observedAt` ≤ the key's last resolving event;
      - a `.notification` never replaces an unresolved question, plan or permission of the same key;
      - otherwise the newer text replaces.
    - `apply(_ event: SessionEvent)`: a non-subagent event of kind `.promptSubmitted`, `.toolStarted`, `.stopped`, `.interrupted`, `.failed`, `.started` or `.ended`, with `timestamp` > the text's `observedAt`, removes it and records the resolving time.
    - `prune(at:)`:
      - request kinds older than `blockedWaitExpiry`, failures older than `finishedWaitExpiry`;
      - resolving times older than `recentSessionWindow`;
      - over `pendingRequestCap`, the oldest go.
    - `shown(for sessions: [SessionSnapshot]) -> [SessionSnapshot.ID: RequestText]`: request kinds while the session `isWaiting`, `.failure` while it is `.failed`; only sessions in the list.

- [ ] **Step 1: Write the failing tests.**
  - Extractor:
    - `askUserQuestionKeepsQuestionsHeadersOptionsMultiSelect`;
    - `exitPlanModeKeepsPlan`;
    - `bashPermissionSummarisesCommand`;
    - `mcpPermissionHasToolOnly` (`tool_input` without known keys → `text == nil`);
    - `elicitationNotificationKeepsMessage`;
    - `authSuccessNotificationGivesNothing`;
    - `stopFailureKeepsCategoryAndDetails`, plus `"something_new"` → `.unknown`;
    - `otherPreToolUseGivesNothing`;
    - `boundsAreApplied`: 6 questions → 4, 9 options → 6, a 10 000-char plan → 4 000 + "…", a header with a newline → a space;
    - `oversizedOrInvalidStdinGivesNothing`;
    - `codableRoundTrip`.
  - Store:
    - `textShownOnlyWhileWaiting`;
    - `laterToolStartResolves`;
    - `notificationDoesNotReplacePermissionText`;
    - `textOlderThanAResolvingEventIsDropped` (insert after apply);
    - `subagentEventsDoNotResolve`;
    - `failureShownOnlyWhileFailed`;
    - `pruneBoundsTheStore`;
    - `storeIsNotEncodable`: `#expect(!(PendingRequestStore() is any Encodable))`.
- [ ] **Step 2: Run** `swift test --filter "ClaudeRequestExtractorTests|PendingRequestStoreTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** Decode stdin with `JSONSerialization`, tolerant: wrong-typed fields are skipped, never fatal.
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 5: Commit**: `feat(core): Claude request text, extracted and kept in memory`.

---

### Task 4: Core + CLI — local socket and the relay's send and deadline

**Files:**
- Create:
  - `Sources/DashboardCore/Integration/RequestTextSender.swift`;
  - `Sources/DashboardCore/Integration/RequestTextListener.swift`;
  - `Sources/DashboardCore/Errors/RequestTextSocketError.swift`;
  - `Tests/DashboardCoreTests/RequestTextSocketTests.swift`;
  - `Tests/DashboardCoreTests/ShortTempDirectory.swift` (test helper, `mkdtemp`).
- Modify:
  - `AppConstants`: `requestSocketFileName = "requests.sock"`, `requestTextMessageLimit = 65_536`, `requestSendTimeout: TimeInterval = 0.25`, `hookRelayDeadline: TimeInterval = 2`, `unixSocketPathLimit = 103`;
  - `SourcePaths`: `requestSocket`;
  - `Sources/edge-dashboard-hook/main.swift`, `hook` branch:
    1. arm the deadline;
    2. read stdin;
    3. write the response;
    4. take `now` once;
    5. record with that `now`;
    6. for Claude, `ClaudeRequestExtractor.request(…, now:)` and `RequestTextSender.send`.

    No warning ever includes stdin or text.
  - `HookCommandTests`.

**Interfaces:**
- Consumes: Task 3 `RequestText`, `ClaudeRequestExtractor`.
- Produces:
  - `enum RequestTextSender { static func send(_ text: RequestText, to socket: URL, timeout: TimeInterval = AppConstants.requestSendTimeout) -> Bool }`:
    - `AF_UNIX` stream, `SO_NOSIGPIPE`, send timeout;
    - writes one JSON object (dates as seconds since 1970), then closes;
    - false on any failure, never throws.
  - `public final class RequestTextListener: Sendable`:
    - `init(socket: URL, onRequest: @escaping @Sendable (RequestText) -> Void)`;
    - `start() throws(RequestTextSocketError)`:
      - binds `0600` on a private queue;
      - an existing path that accepts connections → `.inUse`, untouched;
      - one that refuses → stale, unlinked and replaced;
      - a path over the limit → `.pathTooLong`;
    - `stop()`: closes, and unlinks only if the path is still the inode it bound;
    - each client: uid check, read to EOF or limit + 1 within 0.5 s, decode, call `onRequest`; anything else is dropped silently.
  - `public enum RequestTextSocketError: Error, Equatable, Sendable { case pathTooLong, inUse, system(operation: String, code: Int32) }`.
  - `public var requestSocket: URL` on `SourcePaths`.

- [ ] **Step 1: Write the failing tests.**
  - `RequestTextSocketTests`:
    - `roundTripDeliversOneText`;
    - `noListenerReturnsFalseFast` (< 0.5 s);
    - `listenerThatNeverReadsTimesOut` (a raw socket that accepts and sleeps → false within 0.5 s);
    - `oversizedAndMalformedMessagesAreDropped`;
    - `pathTooLongIsReported`;
    - `staleSocketFileIsReplaced`;
    - `liveSocketIsNotStolen` (`.inUse`, first listener still receives);
    - `stopRemovesOnlyItsOwnSocket`;
    - `socketIsOwnerOnly` (mode `0600`).
  - `HookCommandTests` (data dir = `ShortTempDirectory`):
    - `permissionRequestNeverDecides`: empty stdout, exit 0, for each case in Review Focus 1;
    - `relayDeliversQuestionTextToListener`;
    - `otherToolPreToolUseSendsNothing`;
    - `requestTextNeverReachesDiskOrStderr`: marker in question, plan, command and `error_details` → absent from every file under the data dir and from stderr; the recorded lines keep only kept fields;
    - `relayExitsWithinDeadlineWhenStdinStaysOpen`: exit 0 in < 3 s;
    - Codex and Antigravity responses unchanged (existing tests).
- [ ] **Step 2: Run** `swift build`, then `swift test --filter "RequestTextSocketTests|HookCommandTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** The deadline is a `DispatchSource` timer calling `_exit(EXIT_SUCCESS)`. Antigravity's response is already written by then, so its contract holds.
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`; `ls /tmp/edr-*` is empty afterwards. Expected: green.
- [ ] **Step 5: Commit**: `feat(hook): relay Claude request text over a private local socket`.

---

### Task 5: Core — the engine keeps request texts; `DashboardState.requests`

**Files:**
- Modify:
  - `State/DashboardEngine.swift`:
    - `private var requests = PendingRequestStore()`;
    - `applyRequestText(_:now:)`;
    - `ingest` applies each event to `requests` after `sessions` and prunes both;
    - `state(…)` sets `requests.shown(for: merged)`.
  - `Types/DashboardState.swift`: `public let requests: [SessionSnapshot.ID: RequestText]` (default `[:]`, carried by `withIngestionError`).
  - `State/VisibleProjection.swift`: keeps only visible providers' requests.
  - Tests: `DashboardEngineTests`, `VisibleProjectionTests`.

**Interfaces:**
- Consumes: Task 3 store and types, Task 2 mapping.
- Produces:
  - `public func applyRequestText(_ text: RequestText, now: Date) throws -> DashboardState` on `DashboardEngine`: inserts, rebuilds, saves nothing;
  - `DashboardState.requests`.

- [ ] **Step 1: Write the failing tests.**
  - `questionTextShowsWhileWaitingThenClears`: hook line `PreToolUse AskUserQuestion` ingested, `applyRequestText` with the same `observedAt` → `state.requests[id]?.questions.count == 2`; then a `PostToolUse AskUserQuestion` line → no entry.
  - `textArrivingBeforeItsLineShowsOnceWaiting`.
  - `agentsListedSessionShowsHookText`: an agents snapshot waiting + hook text for the same `sessionId`.
  - `failedSessionShowsFailure`.
  - `requestTextIsNeverSaved`: marker in every text field; after ingest, `applyClaudeAgents` and saves, no file under the data dir contains the marker.
  - `hiddenProviderDropsRequests` (`VisibleProjection`).
- [ ] **Step 2: Run** `swift test --filter "DashboardEngineTests|VisibleProjectionTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift build` (0 warnings) and `swift test`. Expected: green.
- [ ] **Step 5: Commit**: `feat(core): request texts in the dashboard state, memory only`.

---

### Task 6: App — listener wiring, request facts in the Detail, previews, README

**Files:**
- Create `Sources/EdgeDashboard/Views/Console/RequestTextFacts.swift`:
  - **question:** per question, the header in the label, the question text, the options as "· label" lines, "Più risposte possibili" when `multiSelect`;
  - **plan:** "Piano proposto", plan text, at most `Theme.Detail.planLines` lines, tail truncated;
  - **permission:** "Strumento" `CommandBox`, then "Comando" (`Bash`) or "Richiesta" `CommandBox` with `text`;
  - **notification:** "Messaggio".
- Modify:
  - `Services/AppController.swift`: one `RequestTextListener(socket: paths.requestSocket)` started in `start()`, stopped in `stop()` and `prepareToQuit()`. A start error is logged as its case only, and the app runs on. `onRequest` → `Task { await model.applyRequestText(text) }`.
  - `Services/DashboardViewModel.swift`: `applyRequestText(_:) async`.
  - `Views/Console/DetailPanel.swift`: passes `zones.state.requests[session.id]` to both details.
  - `Views/Console/RequestDetail.swift`: `RequestTextFacts` when a text exists. Otherwise today's tool / "Il contenuto è disponibile nell'app di origine". `CommandBox` moves to `DetailParts.swift` so both use it.
  - `Views/Console/SessionDetail.swift`: "Errore" fact (`StopFailureKind` label, then the details) for a failure text.
  - `Constants/CopyConsole.swift`, `Constants/ThemeConsole.swift` (`planLines` 10, `questionGap`, `optionIndent`): the Global Constraints copy.
  - `Views/PreviewSessions.swift`: a two-question wait, a plan wait, a `Bash` permission with `npm test`, a `rate_limit` failure.
  - `README.md`:
    - "Capacità", Claude row: questions, plans and permission commands in the Detail; API errors as "Errore" with the category;
    - "Limiti noti": replace the "mostra lo strumento, non il comando" line; add that with the app closed the Detail of a request seen earlier shows only the tool, and sandbox network requests only the notification message;
    - "Privacy": request text stays in memory and travels only on the owner-only `requests.sock` in the data dir; never in files or logs.

**Interfaces:**
- Consumes: Task 4 listener, Task 5 `applyRequestText` and `DashboardState.requests`, Task 3 types.

- [ ] **Step 1:** Implement the wiring and views (the app target has no tests).
- [ ] **Step 2: Run** `swift build` (0 warnings) and `swift test` (green).
- [ ] **Step 3: Run** `swift build -c release`, then `EDGE_DASHBOARD_DATA_DIR=<scratch> .build/release/EdgeDashboard --render-preview <scratch>`, as in phase 3. Look at the four previews at Edge size.
  - Expected: questions and options readable, the plan cut at 10 lines, the command in the warm box, the failure label under "Errore", no clipping.
- [ ] **Step 4: Commit**: `feat(console): Claude questions, plans and commands in the Detail`.

---

## Controller steps after Task 6 (with Mauro, not for implementers)

1. **Settings diff:**
   - From the new build: `EDGE_DASHBOARD_CLAUDE_SETTINGS=<scratch copy of ~/.claude/settings.json> … setup --only claude --dry-run`.
   - Show Mauro the diff: `PreToolUse` and `Notification` gain `"async": true`; `PermissionRequest`, `PostToolUse`, `PostToolUseFailure` (matcher) and `StopFailure` are new.
2. **Install, only with Mauro's OK:**
   - build and install the app (`scripts/install.sh`: the relay must know the new events before the settings change);
   - then `setup --only claude` from the installed binary, applied after his OK on the diff.
3. **Live check in the Claude desktop app (Code tab), by Mauro:**
   - one `AskUserQuestion`;
   - one plan in plan mode (`ExitPlanMode`), approved once and rejected once;
   - one `Bash` permission in default mode, approved.

   For each, check:
   - recorded lines: the events arrive (`PermissionRequest`, `PostToolUse`, `PostToolUseFailure`), with kept fields only;
   - `grep` for the question / plan / command text in the data dir finds nothing;
   - the Detail shows the text, and the row says question / plan / permission;
   - the wait clears on answer.
4. **`claude agents` during those waits:** note `waitingFor` and save an anonymised sample as a fixture. Confirm or drop the merger rule `hookQuestionBeatsAgentsPermission` accordingly.
5. **Unverified until it happens:** `StopFailure` (no safe way to provoke an API error) and `elicitation_*` dialogs. Listed as partial in the README until a real line exists.
6. **Cost:** relay wall time per `PreToolUse` (async, so off Claude's path) and app CPU with requests visible, against the 5 % target.
