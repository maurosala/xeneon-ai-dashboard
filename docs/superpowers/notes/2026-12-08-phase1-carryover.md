# Phase 1 carry-over

Phase 1 (multi-provider console) was merged into `main` on 2026-12-08. The final whole-branch review was clean after a two-round fix wave. This note keeps what the execution ledger held that later phases still need. The ledger itself was git-ignored scratch.

## Decisions taken during phase 1

| # | Decision | Cost if wrong |
|---|---|---|
| R1 | `noProcess` applies only to sessions that `claude agents` listed earlier and a later valid read omits. Sessions known only from hooks keep their hook state with liveness `unknown`. | Hook-only rows linger until their normal expiry. |
| R2 | The Anthropic toggle reaches `QuotaSelection` through the engine (`setAnthropicAPIEnabled`). | Negligible. |
| R3, R4 | Header-count and view gaps from task 1 were moved to tasks 6 and 7, which rebuilt those views. | None (closed). |
| R5 | Hook `ready` refines agents `idle` while the process lives. Agents `unknown` never overrides the hook state. | A green "Risposta pronta" row can last up to 2 h after the turn ends. |
| R6 | The day's top projects carry per-provider tokens and are filtered by visible provider. | More stored data. |
| R7 | The top-bar "degraded" indicator covers only failing connectors and provider fetches that are stale. Passive snapshots that simply age do not trigger it. | A silent source raises no warning. |
| R8 | The ticker shows the remaining quota ("RES 38%"), like the cards. | Text only. |
| R9 | A negative or non-finite quota value shows "Non disponibile". Above 100% shows "RESIDUO 0%". | A corrupt value above 100 reads as exhausted. |
| R10 | The continuous animations (ring, pulse, ticker) run on Core Animation to keep app CPU under 5%. | More AppKit glue code. |
| R11 | "Statiche" still means "ferma ogni movimento", including the 0.2 s transitions. | Statiche loses its fades. |
| R12, R13 | Final fix wave scope. The I1 residual (phantom "aspetta te" rows) was fixed before merge at Mauro's request. | None (closed). |

## Live checks still to do by hand

These were never run on the Edge or in Flottante:
- tap-to-pin;
- the inactive group toggle persisting;
- ⚙ and "Impostazioni…" in Flottante (Settings must open on top);
- the top-bar window menu;
- swapping the quota secondary row;
- scrolling;
- the medium overlay ✕ and the narrow "‹ Sessioni";
- "Apri nell'app", where `activate()` from a background app may be refused, so consider `NSApp.yieldActivation`;
- whether the first tap on the borderless Edge window gets swallowed;
- animations resuming after occlusion, sleep and Reduce Motion;
- Core Animation surviving Edge↔Standard and full-screen changes;
- the disabled Edge segment in the mode picker.

## Live cost to report at delivery

| Part | Cost |
|---|---|
| App, Live mode | ~0.4% CPU |
| `claude agents` read every 2 s | ~3.5% of one core |
| WindowServer, Live mode | +15–20 points, probably from recompositing the blur |

Options to give Mauro: keep Live, default to Statiche, or lower the rates.

## Deferred minors

### Phase 4 (Claude hooks)
- The top-bar "DATI DATATI" can disappear under `.binaryMissing` once the hooks have taken over every row. Count `.notInstalled` with a non-empty agents view as degraded.
- A subagent `PreToolUse` moves `HookActivity.lastEventAt`, so it can hide a wait only `claude agents` saw. Exclude subagent events.
- After a restart the persisted `lastReceivedAt` can be hours old, because it is saved only on change. Save it when it is more than 60 s behind.
- The loaded `claude-agents.json` counts as fresh until the first read. Mark it stale on load.
- On a hook pid with liveness `unknown`, `openablePID` could open the wrong app after pid reuse. Require `processAlive`.

### Agents polling
- On a drain-wait timeout, `ProcessRunner` returns partial output with `truncated=false`.
- `ProcessRunner` ignores cancellation, so the poller's `stop()` doesn't stop the child process.
- The poller's state machine and the view model's equality skip are untested. Extract a pure next-action function.

### Quotas
- `storeLimits` doesn't stamp `.anthropicAPI`. Two tests build readings with no source.
- `readings(for:)` makes two `queue.sync` calls and is not atomic.
- `QuotaSelection.primary` can pick a corrupt reading. `divergence` compares raw values. Exclude invalid readings from both.
- `QuotaText` mapping lives in the app and is untested. It nearly duplicates `LimitValueFormatter`.
- The freshness formatter is untested for a future `observedAt` and for DST.
- The "FONTI DIVERGENTI" tag is 11 pt. Make it 12–13 pt.
- A Codex `.notInstalled` card says "nessuna lettura".

### Views and layout
- The host-app lookup runs in the view body. Cache it per pid with `.task(id:)`.
- A question row shows `lastAction` in amber, while the detail hides it.
- The zone-split arithmetic sits in views. Move it to a Core helper.
- At the narrow size (500×600) only about 3 rows fit. `RequestDetail` doesn't show the session name.
- No `PreviewData` row with the `unknown` ("Stato non aggiornato") state.
- Small style leftovers:
  - the opacity literals at `TopBar.swift:63` and `DashboardLayouts.swift:92`;
  - the group header uses string interpolation and lacks its doc comment and accessibility trait;
  - `MacName` keeps an empty string cached for the app's lifetime;
  - `DashboardScreen` holds an unowned controller;
  - `ConsoleSettingsControls.swift` holds 2 views, and the "Finestra" label is duplicated.
- Oversized files: `Theme.swift` (~244 lines), `AppController` (~214), `Copy` (~187).
- `LayerMotion.layerValue` and `opacity` are untested in the app target. Move them to Core.
- The ticker snapshot is keyed on size, so it re-renders during live resize.
- `ImageRenderer` ignores the host environment; add a doc comment.
- `beginTime` mixes `CACurrentMediaTime` and `Date()`.

### Earlier tasks
- The doc comment of the `TelemetryLine visible:` parameter should say why it exists.
- The `zeroVisible` + pinned/statistics mode is untested.
- Raw `topProjectsToday` is uncapped, so consumers must project it.
- `StaleDataIndicator` has no test for a hidden provider with `transientError`.
