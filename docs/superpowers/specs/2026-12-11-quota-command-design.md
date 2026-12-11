# `quota` command — short design

## Why

Mauro has a skill that hands work to Codex and Antigravity but cannot tell how much of their 5-hour and weekly
quota is left. The dashboard already knows. Any agent (Claude Code, Codex, Antigravity, a plain script) should be
able to ask, so the answer is a generic command line, not an MCP server tied to one agent.

## Goals

- `xeneon-ai-dashboard-hook quota` prints, for each provider the dashboard has a reading for, what is left of the
  5-hour and weekly windows, when each resets, and how old the reading is.
- `--json` for agents and scripts; plain text otherwise. `--provider claude|codex|antigravity` limits it to one.
- Same numbers as the quota cards: same reading chosen, same rules for stale, reset and not-yet-used windows.
- Works whether or not the dashboard is running; a reading the dashboard no longer refreshes says so (its age and
  status), it is never passed off as current.

## Non-goals

- No MCP server, no network call, no `codex app-server` or `agy usage` launched by the command (approach C, dropped:
  seconds per call and duplicate fetches).
- No talking to the running app (approach B, dropped: fails when the app is closed, new channel for nothing).
- No "which agent should I use" decision: the command reports, the skill decides.
- `scripts/install.sh` does not put the command on the PATH (Homebrew already links it); the README gives the path
  inside the app.

## Approaches

- **A — read the dashboard database (chosen by Mauro).** Read-only open of `dashboard.sqlite` (`limit_readings`),
  same selection and display rules as the cards. Milliseconds, offline, works with the app closed; fresh only while
  the app runs (it polls about every minute).
- B — ask the running app over its socket. Dropped, see non-goals.
- C — query each provider directly. Dropped, see non-goals.

## Design

- New subcommand of the existing CLI (`Sources/xeneon-ai-dashboard-hook`), logic in `DashboardCore` so it is tested:
  load the readings, pick each provider's primary with `QuotaSelection.primary`, build each window with
  `DashboardStateBuilder.display`, report divergence with `QuotaSelection.divergence`.
- Database path from `SourcePaths` (so `XENEON_AI_DASHBOARD_DATA_DIR` moves it, as everywhere else); opened
  read-only, never created or migrated by this command.
- JSON (stable keys, ISO 8601 dates, percentages as numbers):

  ```json
  {
    "generatedAt": "2026-12-11T12:10:00Z",
    "providers": [
      {
        "provider": "antigravity",
        "source": "antigravityCLI",
        "observedAt": "2026-12-11T12:09:20Z",
        "ageSeconds": 40,
        "sourcesDisagree": false,
        "fiveHour": { "status": "official", "remainingPercent": 88.2, "usedPercent": 11.8, "resetsAt": "…" },
        "weekly":   { "status": "official", "remainingPercent": 81.6, "usedPercent": 18.4, "resetsAt": "…" },
        "groups": [
          { "name": "Gemini Models", "fiveHour": { … }, "weekly": { … } },
          { "name": "Claude and GPT models", "fiveHour": { … }, "weekly": { … } }
        ]
      }
    ]
  }
  ```

  `status` is one of `official` (fresh), `estimated` (reading older than 30 minutes), `notYetUsed` (100% left),
  `resetSinceObserved` (the window has reset since the reading; no percentage), `unavailable` (no value).
  `remainingPercent` / `usedPercent` / `resetsAt` are omitted when the status has none.
- Text: one line per provider and window, e.g. `codex  5h  56% left  resets 14:32  (read 40 s ago)`, groups
  indented under their provider.
- Exit codes: 0 with output; 1 when there is no database or no reading (message on stderr, nothing on stdout);
  2 for bad arguments (usage on stderr).
- Readings of every source count, including the Anthropic fetch when it is switched off in Settings: the CLI does
  not read the app's settings. A switched-off fetch stops producing readings, so its last one ages out within
  30 minutes. (Builder's call; cheap to revisit.)

## Left to the builder

File layout, type names, text column widths, the exact usage copy. README (EN and IT) gets a short "Asking for the
remaining quota" section with an example of each format.
