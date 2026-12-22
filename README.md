<p align="center"><img src="resources/AppIcon.png" width="180" alt="Xeneon AI Dashboard icon"></p>

# Xeneon AI Dashboard

<p align="center"><b>English</b> | <a href="README.it.md">Italiano</a></p>

A native macOS app that shows, on a Corsair Xeneon Edge (or in a window on any screen), the console of this Mac's coding agents: remaining subscription quota, sessions waiting for you or at work, the detail of the most urgent request, and tokens over the last 14 days.

Providers: **Claude Code**, **Codex** and **Antigravity**. Each can be hidden from Settings ("Show Claude", "Show Codex", "Show Antigravity"): hiding one filters cards, rows, counts, ticker and detail, but does not stop data collection.

The app is called "Xeneon AI Dashboard": bundle `XeneonAIDashboard.app`, command line `xeneon-ai-dashboard-hook`, LaunchAgent `com.maurosala.xeneon-ai-dashboard`.

![Dashboard on the Xeneon Edge (2560x720)](docs/screenshots/dashboard-2560x720.jpg)

*On the Edge: quota with `BURN` on the left, sessions on two lines in the middle, on the right the detail that follows the most urgent request; at the bottom the coloured ticker and `SYNCED`.*

## Look

A dark console: `#0E1416` background with a thin grid, rounded cards on a translucent surface, a top bar and a full-width ticker at the bottom. State is read from colour, never from colour alone (there is always text too): cyan for `WORKING`, green for `READY`, amber for whoever is waiting for you, coral for errors; providers have their own (Claude orange, Codex violet, Antigravity light blue). Only in `Live` do things move: the pulse of the `WAITING` and `WORKING` dots, the `NEW` glow, event transitions and the ticker; with `Still` or "Reduce motion" everything stands still.

- **Three zones in the wide layout**, 25/50/25: `ACCOUNT QUOTA` on the left, sessions in the middle, `DETAIL` on the right.
- **720 minimum height**: the window never goes below 500 × 720 points (it first opens at 1440 × 720), so `TECHNICAL` and the detail rows stay in view. On the Edge the size is 2560 × 720.
- **`BURN`** (in every quota card): how much of the shown window (5 hours or 7 days) is used per hour, in `%/h`, with a sparkline of the last 3 hours. The rate is the average of the last 30 minutes and needs at least two readings in that span, otherwise it shows `—`; the sparkline has one point every 10 minutes and skips those without readings. A drop in the percentage is a window reset and counts as 0. Readings (provider, window, percentage and time only) are kept for 24 hours: after a restart or a long sleep the curve resumes from them. It is not a forecast: it does not estimate when the quota runs out.
- **`● SYNCED` / `● STALE · <PROVIDER>`**: bottom right, next to the ticker. `SYNCED` when the data of the shown providers is up to date; otherwise `STALE` with the names of the providers whose data is old or unreadable, separated by `·` (for example `● STALE · CLAUDE · CODEX`).
- macOS **"Increase contrast"**: secondary text becomes `#DDE4E5`, card borders and surfaces get denser; state colours do not change (`dashboard-2560x720-contrast.jpg`).

## Screenshots

Generated with `--render-preview` (see Troubleshooting) on sample data, at 1 pixel per point, in `docs/screenshots/`.

**Answer ready.** The detail shows when it finished, today's tokens and the session's recent activity; no preview of the answer.

![Answer ready](docs/screenshots/dashboard-2560x720-detail-ready.jpg)

**Overview.** With no session to follow: `ATTENTION REQUIRED` with the counts, the sources, today's tokens and the latest state changes.

![Overview](docs/screenshots/dashboard-2560x720-overview.jpg)

**Window taller than 720.** The quota cards keep the Edge size and the extra room goes below them; sessions also show "Inactive and ended".

![Tall window](docs/screenshots/dashboard-2560x1000-tall.jpg)

**"Increase contrast".** Lighter secondary text and denser borders, same state colours.

![Increase contrast](docs/screenshots/dashboard-2560x720-contrast.jpg)

All screenshots:

| File | What it shows |
|---|---|
| `dashboard-2560x720.jpg` | Edge, wide three-zone layout (quota, sessions, detail), still |
| `dashboard-2560x720-detail-ready.jpg` | detail of a ready answer |
| `dashboard-2560x720-overview.jpg` | overview (`ATTENTION REQUIRED`) |
| `dashboard-2560x720-contrast.jpg` | like the first, with "Increase contrast" |
| `dashboard-2560x720-pulse.jpg` | like the first, at the peak of the pulse of the rows waiting for you |
| `dashboard-2560x720-detail-request.jpg` | detail pinned on a question, "Inactive and ended" group collapsed |
| `dashboard-2560x720-unavailable.jpg` | data unavailable or out of date (`STALE`) |
| `dashboard-2560x1000-tall.jpg` | taller window: quota cards held at the Edge size |
| `dashboard-1280x360.jpg` | Edge at half size |
| `dashboard-1440x900.jpg` | medium layout: quota and sessions |
| `dashboard-1440x900-detail.jpg` | medium layout with the detail (Statistics) over the sessions |
| `dashboard-600x900.jpg` | narrow one-column layout |
| `dashboard-600x900-detail.jpg` | narrow layout with the full-height detail |
| `dashboard-500x720.jpg` | minimum window size |

## Capabilities

| Provider | Sessions | Quota | Status |
|---|---|---|---|
| Claude | from `claude agents --json --all` (every 2 s with the window visible, 15 s hidden, paused with the displays off) plus the Claude Code hooks | from the status line and, if enabled, from the Anthropic endpoint (undocumented) | ready. If `claude agents` fails the last list stays, with rows marked "stale data", never "zero sessions". If the hooks hear from a session after the last successful read, what they know wins (a close shows "process ended") and the row is no longer marked; with no successful read for 24 hours the listed sessions drop out. Quota shows the time of the reading. A request's detail shows questions with their options (`AskUserQuestion`), the proposed plan (`ExitPlanMode`, at most 10 lines) and a permission's command ("Command" for `Bash`, "Request" for other tools); a session stopped by an API error shows "Error" with the category (for example "Usage limit reached") and the details: partial, because the `StopFailure` event has not been seen live yet |
| Codex | from the Codex hooks (see [Configuring the agents](#configuring-the-agents)) plus the rollouts in `~/.codex/sessions`; permission waits come from `PermissionRequest` | from the Codex app server (`codex app-server`, `codex` bucket, 5 h and 7 day windows) | partial: other buckets and windows are not shown; questions (`request_user_input`) do not go through the hooks and are not detected; no direct control of sessions |
| Antigravity | from the user hooks in `~/.gemini/config/hooks.json` (see [Configuring the agents](#configuring-the-agents)); questions come from `ask_question` | from `agy usage --json` (model groups with 5 h and weekly windows; the ring shows the first group already used, the others are listed below), "Antigravity account quota via CLI" | partial: permission requests are not detected; sign-in and API key states are not told apart; count-only buckets and unknown windows are not shown; whether CLI and IDE quotas are the same pool is not verified; no direct control of conversations |

## Requirements

- macOS 27 or later
- To build: Xcode with the macOS 27 SDK and Swift 6.4. The Command Line Tools alone are not enough: they lack the `SwiftUIMacros` plugin (`@State`, `@Entry`). Installing with Homebrew needs none of this.
- No external dependencies: Apple SDKs only

## Building

```sh
scripts/build-app.sh
```

Creates `dist/XeneonAIDashboard.app` (ad-hoc signed, folder ignored by git). The version lives in the `VERSION` file.

The icon is drawn in Illustrator: the source is `resources/AppIcon.svg` (and `resources/AppIcon.ai`). After a change, `scripts/export-icon.sh` exports the 1024 px master `resources/AppIcon.png` through Illustrator, and `scripts/make-icon.sh` turns it into `resources/AppIcon.icns`.

## Installing with Homebrew

```sh
brew tap maurosala/xeneon-ai-dashboard https://github.com/maurosala/xeneon-ai-dashboard
brew trust maurosala/xeneon-ai-dashboard
brew install --cask xeneon-ai-dashboard
xeneon-ai-dashboard-hook setup
```

The cask downloads the prebuilt app from the latest release, puts it in `/Applications`, links `xeneon-ai-dashboard-hook` into Homebrew's `bin`, and installs and loads the LaunchAgent (like `scripts/install.sh`). `brew trust` is needed once: Homebrew does not load casks from third-party taps until you mark them trusted. The app only has an ad-hoc signature: the cask removes its quarantine attribute, otherwise Gatekeeper blocks it.

`xeneon-ai-dashboard-hook setup` connects the dashboard to Claude Code, Codex and Antigravity: it shows the changes to `~/.claude/settings.json`, `~/.codex/hooks.json` and `~/.gemini/config/hooks.json` and asks before writing them (see [Configuring the agents](#configuring-the-agents)); then open Codex and run `/hooks` to approve its hooks. The cask does not touch these files on its own. The path written is the one inside the app, which stays the same across `brew upgrade`. `xeneon-ai-dashboard-hook install` / `uninstall` still work, but only for Claude Code and without showing the diff.

### Updating with Homebrew

```sh
brew update
brew upgrade --cask xeneon-ai-dashboard
```

`brew update` fetches the tap, where each release updates the cask; `brew outdated --cask` shows whether a new version is there. `brew upgrade` quits the app, replaces it in `/Applications` and starts it again through the LaunchAgent. There is no need to run `xeneon-ai-dashboard-hook setup` again: the hooks point inside the app, a path that stays the same across upgrades. The settings, history and logs stay where they are.

### Uninstalling with Homebrew

**First** `xeneon-ai-dashboard-hook teardown`, then `brew uninstall --cask xeneon-ai-dashboard`. With `--zap` it also deletes history and logs. If you skip the teardown, Claude Code, Codex and Antigravity keep working: the hooks do nothing (Antigravity's only answer `{"decision":"allow"}` to `PreToolUse` and `{}` to other events), but the status line stays empty instead of going back to yours.

Keep a single copy: an install made with `scripts/install.sh` (app in `~/Applications`) must be removed with `scripts/uninstall.sh` before installing with Homebrew (app in `/Applications`), and a Homebrew install must be removed as above before using `scripts/install.sh`. Both use the same LaunchAgent (`com.maurosala.xeneon-ai-dashboard`) and would fight over the launch.

## Asking for the remaining quota

Any agent or script can ask how much of each provider's quota is left:

```sh
xeneon-ai-dashboard-hook quota
xeneon-ai-dashboard-hook quota --json
xeneon-ai-dashboard-hook quota --provider codex --json
```

```text
claude  (anthropicAPI, read 2 min ago)
  5h  87% left  resets 18:29
  7d  66% left  resets Wed 00:59
antigravity  (antigravityCLI, read 29 s ago)
  5h  100% left  resets 19:27
  7d  81.6% left  resets Thu 10:27
  Gemini Models          5h 100% left · 7d 81.6% left
  Claude and GPT models  5h 100% left (not used yet) · 7d 100% left (not used yet)
```

With `--json` each provider has `provider`, `source`, `observedAt`, `ageSeconds`, `sourcesDisagree`, `fiveHour`, `weekly` and `groups` (Antigravity's model groups); each window has a `status` and, when it has them, `remainingPercent`, `usedPercent` and `resetsAt` (ISO 8601, UTC). `status` is `official` (fresh reading), `estimated` (older than 30 minutes, shown with "~"), `notYetUsed` (all of it left), `resetSinceObserved` (the window has reset since the reading), `notOffered` (the plan has no such window: a Codex plan with a weekly limit only; text `no limit on this plan`) or `unavailable` (no data).

The command reads stored quota readings from the dashboard database in read-only mode. `ageSeconds` reports the age of the reading. The CLI considers every archived source and every requested provider. If you turn off “Read Limits from Anthropic”, the Claude card excludes that source, while the command can still select a previously stored Anthropic reading. Exit codes: `0` with output, `1` when there is no usable reading (stdout empty, message on stderr), `2` for bad arguments.

Homebrew puts the command on the PATH. After `scripts/install.sh` it is inside the app: `~/Applications/XeneonAIDashboard.app/Contents/Resources/bin/xeneon-ai-dashboard-hook`.

## Installing from source

```sh
scripts/install.sh
```

The script, in order:

1. builds (skip with `--no-build`);
2. copies the app to `~/Applications/XeneonAIDashboard.app`;
3. installs and loads the LaunchAgent `~/Library/LaunchAgents/com.maurosala.xeneon-ai-dashboard.plist` (the app starts at login; if it crashes it restarts, if you choose "Quit" from the menu it does not);
4. shows the diff of the changes to `~/.claude/settings.json` and asks before applying them. If the file changes while the script waits for confirmation, it refuses the change and asks you to rerun it. The script skips integration if you decline or provide no answer.

The script only connects Claude Code (with `xeneon-ai-dashboard-hook setup --only claude`). For Codex and Antigravity run `~/Applications/XeneonAIDashboard.app/Contents/Resources/bin/xeneon-ai-dashboard-hook setup --only codex` afterwards (and approve the hooks with `/hooks` in Codex) and `setup --only antigravity`.

Options: `--dry-run` (prints every action and the diff, changes nothing), `--no-build`, `--skip-launchctl`.
To try the scripts without touching the system, every destination can be moved: `XENEON_AI_DASHBOARD_APPS_DIR`, `XENEON_AI_DASHBOARD_LAUNCH_AGENTS_DIR`, `XENEON_AI_DASHBOARD_LOG_FILE`, `XENEON_AI_DASHBOARD_CLAUDE_SETTINGS`, `XENEON_AI_DASHBOARD_CODEX_HOOKS`, `XENEON_AI_DASHBOARD_ANTIGRAVITY_HOOKS`, `XENEON_AI_DASHBOARD_DATA_DIR` (and `XENEON_AI_DASHBOARD_LAUNCHCTL` to use a fake launchctl).

On first launch the app imports the whole log history (about a minute with many GB of transcripts): until it is done it shows "First import of the logs…". Sessions listed by `claude agents` appear right away; statistics and quota arrive when the import is done (on later launches the archived ones show at once). After that, each update reads only the new lines.

### Fonts and licences

The fonts live in `resources/fonts/` and `scripts/build-app.sh` copies them into `Contents/Resources/Fonts/`: the app downloads nothing. If they are missing, the app writes `fonts: bundled fonts unavailable, using system fonts` to stderr and uses the system fonts. They are Space Grotesk and Space Mono (SIL Open Font License, `OFL-SpaceGrotesk.txt` and `OFL-SpaceMono.txt`) and Ubuntu (Ubuntu Font Licence, `UFL.txt`); the licence texts travel with the files.

## Releasing a version

1. Update `VERSION` (SemVer `MAJOR.MINOR.PATCH`, no `v`) and `clientVersion` in [CodexAppServerKeys.swift](Sources/DashboardCore/Constants/CodexAppServerKeys.swift), then merge into `main`.
2. Create and push the tag with the same value:

   ```sh
   git tag 1.2.3 && git push origin 1.2.3
   ```

The `Release` workflow (`.github/workflows/release.yml`) checks that the tag matches `VERSION` and is on `main`, runs the tests, builds the app, publishes the GitHub release with `XeneonAIDashboard-<version>.zip` and updates the version and sha256 in `Casks/xeneon-ai-dashboard.rb` with a commit on `main`. The `CI` workflow builds and tests every push to `main` and every pull request.

## Uninstalling

```sh
scripts/uninstall.sh
```

Restores `settings.json`, removes the dashboard hooks from the Codex and Antigravity `hooks.json` (with `xeneon-ai-dashboard-hook teardown --only codex` and `--only antigravity`: shows the diff and asks; with `--dry-run` it only shows the diff), unloads and removes the LaunchAgent, quits the app, removes it and asks whether to delete the history too. If either teardown fails the script warns, says how to redo it by hand, and carries on. Supports `--dry-run`, `--skip-launchctl` and the same overrides. The backup files `settings.json.xeneon-ai-dashboard.bak` and `hooks.json.xeneon-ai-dashboard.bak` stay where they are.

**Always run `scripts/uninstall.sh` before deleting the app by hand**: `settings.json` and the Codex and Antigravity `hooks.json` point to the binary inside the app. Without the app those commands do nothing (they exit with code 0 and no output; Antigravity's print only the neutral answer, `{"decision":"allow"}` to `PreToolUse` and `{}` to other events): the agents keep working, but the original status line is no longer shown until you uninstall (or run `xeneon-ai-dashboard-hook teardown` from another copy of the binary). Earlier versions wrote commands without this guard: run `xeneon-ai-dashboard-hook setup` again to update them (then re-approve the hooks with `/hooks` in Codex).

The original status line is restored from `original-statusline.json`; if that is missing or unreadable, from the one saved in `settings.json.xeneon-ai-dashboard.bak`. If neither exists, the dashboard's status line is removed without a replacement and the script prints a warning.

## Configuring the agents

```sh
xeneon-ai-dashboard-hook setup [--only claude|codex|antigravity] [--dry-run] [--yes]
xeneon-ai-dashboard-hook teardown [--only claude|codex|antigravity] [--dry-run] [--yes]
```

`setup` adds the dashboard hooks, `teardown` removes them. For each agent, in the order Claude, Codex, Antigravity, the command shows the diff of the file it would change (`~/.claude/settings.json`, `~/.codex/hooks.json`, `~/.gemini/config/hooks.json`) and asks "Apply to <path>? [y/N]": `y` or `yes`, in any case, applies; any other answer (or none, including `s` or `si`, which earlier versions accepted) skips that agent. If the file is already set it prints "<Name>: already configured". The file is rewritten in the dashboard's format (sorted keys, 2-space indent, `"key" : value`): if the current one is formatted differently, the diff starts from the already reformatted file, so it shows only the real changes, and is preceded by "Note: the file will be reformatted."

- `--only claude|codex|antigravity`: a single agent;
- `--dry-run`: prints the diffs and writes nothing;
- `--yes`: applies without asking.

Before the first change the file is copied once to `<file>.xeneon-ai-dashboard.bak`; the write is atomic, follows symlinks and keeps permissions. If the file changes between the diff and the confirmation it is not written: run the command again. An error on one agent does not undo those already applied (exit code 70).

In Codex, `setup` adds to `hooks.json` a hook for `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest`, `Stop`, `Interrupt`, `SubagentStart` and `SubagentStop` (command `xeneon-ai-dashboard-hook hook codex <Event>`, asynchronous with a 5 s timeout; `SessionEnd` synchronous with a 3 s timeout). Codex runs only approved hooks: after setup **open Codex and run `/hooks`** to approve them. If the app is removed the commands do nothing (they exit with code 0 and no output). `teardown` removes only the dashboard's entries; if nothing else is left in `hooks.json` it deletes the file (if it is a symlink it does not delete it: it writes `{}` into the file it points to). `~/.codex/config.toml` is never touched.

In Antigravity, `setup` adds to `~/.gemini/config/hooks.json` a single entry, keyed `xeneon-ai-dashboard`, with a hook for `SessionStart`, `PreInvocation`, `PostInvocation`, `Stop`, `PreToolUse` and `PostToolUse` (command `xeneon-ai-dashboard-hook hook antigravity <Event>`, 5 s timeout; `PreToolUse` always answers `{"decision":"allow"}` and never blocks a tool, other events `{}`). If the app is removed the commands exit with code 0 and give the same answer, recording nothing. That global file serves the Antigravity App, CLI and IDE. The hooks apply to new conversations, not to those already open. `setup` replaces the whole `xeneon-ai-dashboard` entry (even one with an old path) and touches no other key; if the entry is not an object, or the file is not a JSON object, it refuses and writes nothing. `teardown` removes only the `xeneon-ai-dashboard` key; if nothing else is left it deletes the file (if it is a symlink it does not delete it: it writes `{}` into the file it points to).

For Claude, `setup` / `teardown` make the same changes as `install` / `uninstall` (described below), but show the diff first.

## What it changes in Claude Code

In `~/.claude/settings.json` (backed up once to `settings.json.xeneon-ai-dashboard.bak`):

- adds a hook for each of these 10 events: `UserPromptSubmit`, `Stop`, `SessionStart`, `SessionEnd` (synchronous, as before), `PreToolUse`, `Notification`, `PermissionRequest`, `PostToolUse`, `PostToolUseFailure`, `StopFailure` (asynchronous). Command `xeneon-ai-dashboard-hook hook <Event>`, 5 s timeout, always exits with code 0;
- asynchronous hooks (`"async": true`) never slow Claude Code down and cannot decide anything: no permissions, blocks or rewrites. `PostToolUse` and `PostToolUseFailure` use the matcher `AskUserQuestion|ExitPlanMode` (questions and plans only); the others have no matcher. Since Claude Code does not apply the timeout to asynchronous hooks, the relay stops on its own after 2 s;
- anyone who installed the previous version is updated in place: `PreToolUse` and `Notification` become asynchronous, the 4 new events are added, no duplicates, and other people's entries are left alone;
- wraps the status line: `xeneon-ai-dashboard-hook statusline` saves the limits and then runs the original command, returning the same output. The original command is kept in the data folder (`original-statusline.json`);
- the commands are guarded: if the app is removed without uninstalling they do nothing (they exit with code 0 and no output) and Claude Code keeps working, with an empty status line;
- it removes or replaces nothing that is already there; uninstalling removes only the app's entries and restores the original status line.

`~/.codex/config.toml` is not touched and `~/.codex/hooks.json` changes only with `setup` / `teardown` (including the one run by `scripts/uninstall.sh`); `~/.claude/projects` and `~/.codex/sessions` are read-only.

## Where the data lives

`~/Library/Application Support/XeneonAIDashboard/`:

- `dashboard.sqlite` token history, plus 24 hours of quota samples (provider, window, percentage and time only) for BURN
- `hook-events.jsonl` events received from the hooks (rotated at 5 MB into `.1`)
- `hook-events.jsonl.lock` empty file used to coordinate writes with log rotation
- `claude-limits.json` latest limits read from the status line
- `sessions.json` state of recent sessions (so a permission request stays visible after an app restart)
- `original-statusline.json` original status line (only while the integration is active): **needed to uninstall**
- `requests.sock` local socket the app receives Claude's request text on (only while the app is open, no data on disk)

App log: `~/Library/Logs/XeneonAIDashboard.log`.

## Modes

Chosen from the menu, from Settings ("Window": Edge / Standard / Floating) or from the button at the top right of the dashboard.

- **Edge**: borderless, full screen on the display whose name contains `XENEON EDGE` or that is 2560x720 pixels. It is the default when the Edge is connected; if the Edge is disconnected the window switches to Standard and goes back when you reconnect it.
- **Standard**: a normal resizable window on any screen, with its position remembered. Used if the Edge is missing at launch. If the Edge is connected later there is no automatic jump: switch from the menu.
- **Floating**: like Standard, but stays above other windows without stealing focus. It does not imply "All Desktops"; in full screen it stops floating and resumes on exit.
- **Full Screen**: from Standard or Floating, with the green button or "Full Screen" (⌃⌘F) in the menu; the same item brings it back to a window. The layout adapts to the new size. With `Translucent`, in full screen the black of the dedicated Space is behind it. Switching from full screen to Edge mode first leaves full screen, then moves to the Edge. Edge mode stays a borderless strip.

If a window's screen disappears, the window is moved to an available screen.

The layout follows the size: **wide** (quota, sessions and detail side by side at 25/50/25 under the top bar), **medium** (quota and sessions; the detail opens over the sessions when you tap a row) and **narrow** (one column; full-height detail with "‹ Sessions" to go back). Each zone scrolls on its own. The chart button (STATISTICS) is a toggle: one click shows the statistics, a second click in the same place goes back to the sessions. A click on a row pins the detail on that session (the row gets an outline); to go back to following the most urgent request on its own: in the wide layout a second click on the pinned row, in the medium and narrow layouts closing the detail (✕ or "‹ Sessions"). In the medium and narrow layouts a click on a row always opens the detail on that session. A click on a quota card shows only that provider's sessions: the card lights up in the provider's colour and the sessions header adds "ONLY CLAUDE", with the counts of the filtered list. A second click on the same card, or on the label, shows them all again; a click on another card switches to that provider. The filter is not saved, and the top bar, the ticker and the detail stay on all sessions, so a request from another provider stays in view.

## Room

Press **ROOM** in the top bar to switch between the list and the room. Quotas stay on the left. Select a card to filter sessions. Each provider has a fixed avatar. Claude uses the fox, Codex the robot and Antigravity the pilot.

The clock menu next to **ROOM** in the top bar hides idle, ready, failed and unknown sessions after 30 minutes by default. Choose 15, 30, 60 or 120 minutes. Working sessions, input requests and sessions running background commands stay visible. Room and Stream use the same cutoff. Stream keeps older and ended sessions under `Inactive and ended`. AUTO keeps its 10-minute priority window. Changing the cutoff immediately redistributes the visible characters without sending them through the door.

New sessions enter through the door on the right. Changing filters reveals existing sessions without replaying their entrance. Characters keep the same step frequency as the room fills up and they get smaller. Idle and failed characters stay still. Working characters pause for 2–5 seconds. All other walkers pause twice as long (4–10 seconds). Walkers can cross paths. They stop in place, even when they overlap. Idle characters display “z z z”. Failed characters display a skull in the same spot. Characters waiting for input or approval stop in place and keep a bubble above their heads until the wait ends. Click the bubble or character for details, then respond in the provider app. Characters stay when an answer is ready and leave through the door when their process ends or the session disappears. A dog indicates a background command detected by Claude. Still and Reduce Motion make transitions immediate.

## Supervision

The right-hand panel ("DETAIL") follows on its own the session that deserves attention, or stays on the one you chose.

- **AUTO**: `AUTO · SUPERVISING` appears at the top right of the panel, and the row shown in the list is outlined and marked with ◉. Priorities:
  1. a request (`Waiting for approval` / `Waiting for answer`): always the oldest;
  2. an error from the last 10 minutes;
  3. a ready answer from the last 10 minutes;
  4. a working session.

  The panel does not jump between sessions of equal priority and does not change when a working session switches tool. A ready answer loses precedence over a working session after 10 minutes, even without new events. With none of these it shows the overview (`SYSTEM OPERATIONAL`).
- **MANUAL**: tapping a row (in the list or in "Recent activity") pins the panel on that session. In place of the indicator the `SHOW MOST URGENT` button appears, which goes back to AUTO. A second tap on the pinned row (wide layout) and closing the detail (✕ or "‹ Sessions") also go back to AUTO.
- **Unseen requests**: if a request arrives while you are in MANUAL, or with the detail closed in the medium and narrow layouts, the row gets the `NEW` label, the `N NEEDS YOU` count at the top gets a yellow outline and `SHOW MOST URGENT` turns yellow. Everything clears at your next choice: requests visible at that moment count as seen, those that appear later do not. With `Live` the `NEW` label glows only once per request, even if the row is redrawn.
- **List**: requests, then `ERRORS` (errors included by the Room filter), ready answers, working sessions, visible idle or unknown sessions and "Inactive and ended". Within each group the order does not change when the tool changes.
- **Top bar**: the Mac's name and the pills `N WORKING` (cyan), `N NEEDS YOU` (amber, highlighted when above 0), `N READY` (green) and `N ERRORS` (coral, only when there are errors included by the Room filter); on the right the Mac's load (`CPU 23% · MEM 41%`: processor busy share and memory pressure, amber or red under load, read every 2 seconds only while the dashboard is visible, hidden when the bar is too narrow), STATISTICS, settings and the window mode.
- **Recent activity**: under the list, the event log (requests, ready answers, start of work, fainter tool changes, errors with their category, session ends), newest first, at most 200. When open, it takes all the height the list leaves free and scrolls when there are more events. In the wide layout, if the list leaves room, it is open; otherwise it starts collapsed. The choice to open or close it is saved. A tap on a row pins the detail on that session, if it still exists.
- **Bottom ticker**: the last 10 main events (`14:05 // CLAUDE NEEDS YOU // 14:04 // CODEX ANSWER READY …`), each in its state's colour (amber for waiting on you, green for ready answers, cyan for work, coral for errors); on the right `● SYNCED` or `● STALE · <PROVIDER>`. With no events it shows the counts (`2 WORKING // 1 NEEDS YOU // 3 READY`). With `Still` or "Reduce motion" it does not scroll: it shows the most recent events that fit the width.
- **Request detail**: `NEEDS YOU · WAITING FOR APPROVAL` (or `WAITING FOR ANSWER`) with the waiting time, the reason, the question, the plan or the command when present (tool and command in amber-bordered boxes) and the folder. No button approves, answers or opens the session: the dashboard only observes, and you reach the session from the app it runs in.
- **Working session detail**: duration, last operation ("Last operation"), `Session tokens today` (only when the session has tokens today) and `RECENT ACTIVITY` with its last 5 events. Pid, full path and process state are in `TECHNICAL`, collapsed by default; the choice is saved.
- **Ready answer**: the completion time ("Completed"). No preview of the answer: you read it in the session's app.
- **Error**: the category (for example "Usage limit reached"), when Claude sends it, and the time ("Failed").
- Ready answers and errors also show `Session tokens today` (when there are tokens today), `RECENT ACTIVITY` with the session's last 5 events and `TECHNICAL`, like a working session.
- **Overview (`SYSTEM OPERATIONAL`)**: the counts of working, ready and inactive sessions (the same number as "Inactive and ended (N)" in the list, ended sessions included); sources with a problem, with the same text as the quota card (for example "agy CLI not found", or "data not updated: timeout" for a failed read), or "All sources connected"; this Mac's tokens today ("This Mac today"); the last 5 state changes (tool changes stay in the session detail). Statistics stay on the STATISTICS button.
- **`ATTENTION REQUIRED` overview**: the same overview when there are requests or errors included by the Room filter (in MANUAL, or with supervision off). The title turns yellow and the counts start with `N NEEDS YOU` (yellow) and `N ERRORS` (coral).
- **Quota and tokens**: the left zone is called `ACCOUNT QUOTA` because it shows the accounts' quota; "This Mac today" (statistics and overview) is this Mac's usage; `Session tokens today` (detail) is the session's. Context usage is not shown.
- **Setting**: in Settings…, `Supervision` section, the `Follow the most urgent session automatically` checkbox (on by default). When off, the app starts on the overview (`SYSTEM OPERATIONAL`, or `ATTENTION REQUIRED` if something is waiting) and never enters AUTO: `SHOW MOST URGENT` pins the most urgent session (the oldest request, then the oldest error), and if the pinned session disappears it goes back to the overview.

A hidden provider ("Show …" off) appears in none of these parts: not in the priorities, not among unseen requests, not in the log or the ticker.

## Menu bar menu

- Mode (Edge / Standard / Floating), with the current one checked; Edge only when it is connected
- Show Window
- Full Screen (⌃⌘F), only in Standard and Floating
- Keep Displays Awake (turns the display-sleep block on and off)
- Refresh Now. Rescans local sources and brings forward Claude, Codex and Antigravity reads when their settings and retry schedules allow it. See the results in Settings… → Integrations.
- Read Limits from Anthropic (turns on and off the limits read and the Claude Code token renewal, see Privacy), with the read status below it, starting with `Anthropic limits:`:
  - `updated at 09:05` (or `updated yesterday at 23:59`, `updated on 30/11 at 14:07` when it is not from today);
  - `waiting…` before the first read, `off` with the checkbox cleared;
  - `Claude Code token not found`, `` token expired, run `claude` to renew it `` or `` access denied, run `claude` to renew the login ``: start `claude` to renew the login;
  - `` login expired, run `claude` in Terminal and log in ``: Anthropic refused the automatic token renewal (see Privacy);
  - `` token renewed but not saved, run `claude` in Terminal and log in ``: limits update with a renewed token the dashboard keeps only in memory, because it could not save it in the Keychain (see Privacy);
  - `cannot save the renewed token in the Keychain`: the Keychain item cannot be rewritten, so the token is not renewed (see Privacy);
  - `network unavailable, retrying` (no network, busy server or too many requests) and `unrecognized response`.

  If a read fails after a successful one a second line appears, `Last update at ...`, so you can see how old the shown limits are. After waking from sleep the app waits 5 seconds before reading, and if the network is not ready yet it retries once after 30 seconds.
- Settings… (⌘,): appearance, window mode, shown providers (see Appearance settings), Anthropic limits (the same checkbox as the menu, with the token renewal explained) and supervision (see Supervision)
- Quit

The ⌃⌘F and ⌘, shortcuts also work with the menu closed, while the dashboard or settings window is in front.

## Appearance settings

"Settings…" in the menu opens a small window with the dashboard's appearance, the window mode and the shown providers. Choices apply at once, in every mode, and are saved in the app's preferences.

- **Background**: `Solid` (default) or `Translucent`. `Translucent` lets you see what is behind, like Terminal's "Pro" profile; grid, text and panels stay solid.
- **Opacity**: from 30% to 100% (default 80%), how dark the semi-transparent background is; "Full Opacity" brings it back to 100%. Active only with `Translucent`.
- **Blur**: on by default, blurs what is behind the window. When off, only the translucent background remains, which for legibility does not go below 60% opacity (the window says so with a note). Active only with `Translucent`.
- **Animations**: `Live` (default) or `Still`. `Still` stops all motion.
  - The background, grid, panels and chart are always still.
  - With `Live` only two things move continuously: the pulse of the `WAITING` and `WORKING` dots (with the amber glow of the rows waiting for you) and the bottom ticker. Core Animation moves them, not SwiftUI: the app redraws nothing on every frame. The app asks for 20 frames per second, but macOS may not honour it.
  - With `Live` changes (a row changing state, a ring's value, the detail switching to another session, a newly arrived request glowing once) have a 0.2 s transition; the refresh every 5 s animates nothing unless a value changes.
  - `Still` and macOS "Reduce motion" stop everything: continuous animations, transitions and the glow of newly arrived requests. Continuous animations also stop with the window covered or hidden and with the displays off.
  - Measured usage (release build, Standard window visible, one request waiting, `top` every 5 s): about 0.4% CPU for the app with both `Live` and `Still` (target: under 5%). With `Live` the frame work moves to macOS's WindowServer, which composites the window: in the same tests it used 15–20 points more than with `Still`. On an always-on Mac `Still` remains the lightest choice.
  - Total cost with the window visible: app about 0.4%; `claude agents` reads every 2 s about 3.5% of one core, in child processes (about 0.07 s of CPU per read, not counted in the app's 0.4%); WindowServer 15–20 points more with `Live`.
  - Codex quota: the app keeps its own `codex app-server` process open (about 75 MB resident memory, almost zero CPU between reads), queried every 60 s with the window visible and every 300 s hidden. With the displays off the process is closed and restarts on wake; if Codex is not installed nothing starts.

Accessibility: macOS "Reduce transparency" makes the panels opaque (without changing the saved preference), "Increase contrast" strengthens borders and text.

## Integrations and notifications

Open Settings… → Integrations and expand a provider to see the CLI check and its time, the last hook observed, and the time of the selected quota reading. If there is no recent hook to show, the section includes the setup command. Refresh Now performs the same refresh as the menu item.

In Settings… → Supervision, turn on “Notify me of new requests when the dashboard is hidden” and allow macOS notifications. A new request from a provider shown in Settings can post a notification when the dashboard is covered or closed. The notification contains the provider and project names. Clicking it brings the dashboard forward. This option is off by default.

## Privacy

Everything stays on the Mac, with three exceptions.

**Anthropic.** The app contacts only two Anthropic addresses, always over HTTPS: `api.anthropic.com` for the limits and `platform.claude.com` to renew the login. Every 5 minutes, and when a Claude session ends a turn (at most once a minute, never while it is slowing down after errors), it makes a GET request to `api.anthropic.com` to read your limits (5 hours and week), using the Claude Code token, read from the Keychain on every request. **Token renewal:** when the Claude Code token has expired, or expires within 5 minutes, and is needed to read the limits, the dashboard renews it on its own the way Claude Code does: it re-reads the Keychain item (if `claude` has renewed it in the meantime it uses that one), first checks that it can rewrite it (item account readable, a size `security` accepts: if not the menu says `cannot save the renewed token in the Keychain` and nothing is sent, so the refresh token is not used up), sends the refresh token with a POST request to `platform.claude.com`, rewrites in the "Claude Code-credentials" item only the new token, the new refresh token and the new expiry (everything else stays as it is) with `security`, and re-reads the item to check the save succeeded. If Anthropic has already issued the new token but the save fails, the old refresh token is no longer valid: the dashboard then uses the new token keeping it only in memory until it quits (never on disk), the menu says `` token renewed but not saved, run `claude` in Terminal and log in ``, and the next renewal uses the in-memory refresh token, never the old one, until the Keychain item changes. One renewal at a time; after an error it retries no sooner than 15 minutes later (right after waking from sleep); if Anthropic refuses the renewal the menu says `` login expired, run `claude` in Terminal and log in `` and the app does not retry until the item changes. On error it never writes to the Keychain. Token and refresh token live only in the Keychain item (and, for the unsaved token, in the app's memory): never in files, logs or environment variables. To write the item the app does what Claude Code does: if the item fits in one `security -i` line (at most 4096 bytes) it passes it on standard input; if it is longer (this happens when the item also holds MCP sign-ins, `mcpOAuth`) it passes it, in hexadecimal, as an argument to a single short-lived `security add-generic-password` process, started without a shell and with an empty environment, a choice approved by Mauro: for those few moments the value is visible in the process arguments to other programs of the same user, as when Claude Code writes it. Redirects are not followed (the token cannot end up at another address) and only a response from the called address is accepted; the network session is ephemeral, with no cache or cookies on disk. To turn off reading and renewal clear "Read Limits from Anthropic" in the menu or in Settings: from then on the app does not read the Keychain, does not renew the token and makes no requests to Anthropic.

**OpenAI (Codex).** To read the Codex quota the app starts its own `codex app-server`, which contacts OpenAI with the sign-in already done in Codex: every 60 s with the window visible, every 300 s hidden, no reads with the displays off. The app does not read or store Codex credentials, never asks to renew them and uses only the account and limits reads (never sessions or model requests). If Codex is not installed nothing starts.

**Google (Antigravity).** To read the quota the app runs `agy usage --json`, which contacts Google with the sign-in already done in Antigravity to read the account quota: every 60 s with the window visible, every 300 s hidden, no reads with the displays off. It never sends a prompt or a model request. If `agy` is not installed nothing starts.

**Session titles (local reads).** A row's title is the name given by the provider, then the project folder, then "Conversation" with the last six hex digits of the id (dashes excluded). For Codex the app asks its own `codex app-server`, only while it is already running for the quota, for the thread name (`thread/read` without turns): it reads only `name`, never the preview or the first message. If the thread has no name yet it asks again on later reads, at most 5 times and for 10 minutes from when it first sees the session; after 2 failed exchanges it stops. For Antigravity it reads `~/.gemini/antigravity/conversation_summaries.db` read-only (undocumented): only `conversation_id`, `title`, `nesting_depth` and `parent_conversation_id` of conversations already seen (a conversation still without a title is re-read at most every 45 seconds, for 10 minutes), never `preview`, `raw_summary` or the search index. The database is read without ever writing to it: no byte changes, not even in the `-wal` and `-shm` files, and no file is created in that folder. Antigravity subagent conversations do not appear as rows or in the counts. Titles stay in memory, not on disk.

Nothing else leaves the Mac. `hook-events.jsonl` keeps only the fields the dashboard needs: `session_id`, `cwd` (project folder), event name, tool name (`tool_name`), notification message and type (the message is recorded as is, including MCP elicitation requests), subagents' `agent_id`, and for Codex `turn_id`, `source` (how the session started) and `agent_type`, plus the time. **Never the text of prompts, tool input or output** (commands, files, contents), nor the model's answers, the transcript path or the `reason` of permission requests. For Antigravity a line keeps only `conversationId`, event name, `cwd`, `workspacePaths`, `modelName`, `stepIdx`, `invocationNum`, `fullyIdle`, `terminationReason`, `continuationActive`, of a tool only `id` and name, and the derived surface (`app`, `cli`, `ide`, or `unknown` when the transcript path is not recognised): **never** `lastUserInput`, tool arguments (`toolCall.args`), `transcriptPath`, `artifactDirectoryPath` or `error`. It is rotated at 5 MB (a single `.1` file remains).

**Request text (Claude).** Questions and options, plans, a permission request's command or path, notification messages and API error details are used by the detail. The hook relay sends them to the app, one object per connection, on the local socket `requests.sock` in the data folder: the socket is accessible only to its owner (permissions `0600`, the data folder is made `0700` at launch) and the app accepts only processes of the same user. The app keeps them only in memory, and forgets them as soon as the session moves on or the app quits. Questions, options, plans, commands and error details never end up in a file (`hook-events.jsonl`, `sessions.json`, the database or anything else) or in the logs; if the app is not open the relay discards them. A notification's message is the exception: as before this version, `hook-events.jsonl` records it anyway in the `Notification` event line (see above).

**Event log.** "Recent activity" and the ticker keep for each event only provider, session, project, state kind, tool name, error category, time and source (`HOOKS` or `CLAUDE AGENTS`): never the text of requests, prompts, messages or answers. The log lives only in memory and is never written to disk.

To delete the saved events, remove `hook-events.jsonl` and `hook-events.jsonl.1` from the data folder and keep the lock file. **Do not delete the whole data folder while the integration is installed**: it contains `original-statusline.json`, which is needed to restore the status line. To remove everything use `scripts/uninstall.sh`, which at the end asks whether to delete the history too.

## Quota sources

The `ACCOUNT QUOTA` zone has one card per provider. Each card shows the **remaining** quota ("REMAINING 38%") and at the top right the time of the last reading: "14:47" if from today, "yesterday 23:40", or "30/11 14:07"; with no reading there is no time. ⇄ at the right end of the `ACCOUNT QUOTA` heading puts the other window (5 hours or 7 days) in the ring of every card at once; a card with a reading for only one window keeps showing that one. Readings come from sessions (Claude status line, Codex rollouts), from the Anthropic endpoint (undocumented, if enabled), from the Codex app server or from Antigravity's `agy` CLI.

Readings are kept separate per source, never mixed. A fresh reading from the provider (from Anthropic if enabled, the Codex app server or Antigravity's `agy` CLI, within 30 minutes) always wins over those derived from sessions (Claude status line, Codex rollouts); otherwise the most recent reading is shown, even an old one from the provider. If sources differ by more than 5 points the card says "sources disagree". A window whose reset has already passed shows "awaiting update" without a percentage. A never-used window (Antigravity reports a reset in 1970) shows the remaining quota, 100%, with "not yet used".

## Troubleshooting

- The app does not start at login: check `~/Library/Logs/XeneonAIDashboard.log` and `launchctl print gui/$UID/com.maurosala.xeneon-ai-dashboard`.
- Checking the look without a screen: `dist/XeneonAIDashboard.app/Contents/MacOS/XeneonAIDashboard --render-preview <folder>` saves the JPEG previews listed in Screenshots (animations frozen at a fixed phase, so reproducible). It does not write to the app's preferences.
- Claude Code does not update the dashboard: check that `settings.json` contains the `xeneon-ai-dashboard-hook` entries and that the path still exists (after moving the app run `xeneon-ai-dashboard-hook setup` again from the new location: it updates the path in `settings.json`, in Codex's `~/.codex/hooks.json` and in Antigravity's `~/.gemini/config/hooks.json`).

## Manual checks

`swift test` covers Core, the CLI, hook ingestion, dashboard actions, rendering, and polling with test processes. After building, `python3 scripts/ci-smoke.py` verifies the ZIP, previews and installer with temporary destinations. Use the checks below for live windows, displays, notifications and provider accounts.

| Test | What to do | Expected |
|---|---|---|
| F | `Background` `Solid` then `Translucent` | Supervision, log and ticker work the same in both |
| G | Move `Opacity`, quit and reopen the app; turn off `Blur` | Applied at once, remembered on restart; without blur it does not go below 60% |
| H | Turn `Blur` on and off, quit and reopen the app | Text legible, no visible slowdown, choice remembered |
| I | `Animations` `Live` then `Still` (also with "Reduce motion") | With `Still` no pulse and a still ticker, no transitions; rows, counts, NEW and detail still update |
| J | Standard mode: resize across wide, medium and narrow layouts | Correct layout at every size; AUTO, MANUAL and `SHOW MOST URGENT` work; the detail opens and closes with ✕ / "‹ Sessions" |
| K | Floating mode | Stays above other windows without stealing focus; transparency as in Standard; taps on rows and buttons work |
| L | With the Xeneon Edge connected | Recognised; Edge mode active; fills the screen at 2560 × 720; AUTO/MANUAL work; text legible; disconnecting it switches the window to Standard and reconnecting it goes back to the Edge |
| M | "Read Limits from Anthropic" on | The menu says `Anthropic limits: updated at …` and the Claude card shows the reading; an error shows in the menu. Do not force a token renewal to test it |
| N | "Read Limits from Anthropic" off | The menu says `Anthropic limits: off`; no requests to `api.anthropic.com` or `platform.claude.com` (for example with a network monitor); Claude sessions keep updating |
| Q | Enable notifications, hide the dashboard and trigger a request | One notification with the provider and project. Clicking it brings the window forward. A new request with the dashboard visible stays on the dashboard |
| R | Start a session for each configured provider and use Refresh Now | Integrations shows the new hook time and the CLI check outcome. The selected quota timestamp advances when the service returns a new reading |
| S | With the Standard window in front, use ⌘, and ⌃⌘F. Check the toolbar and rows with Tab and VoiceOver | The shortcuts open Settings and toggle full screen. Focused controls have names and can be activated |

In each of the three modes (Edge, Standard, Floating):
- with a working session, a new request brings the detail to it (`AUTO · SUPERVISING`);
- tapping another row keeps the detail there and `SHOW MOST URGENT` appears; a new request gets `NEW`, outlines `N NEEDS YOU` and turns the button yellow;
- `SHOW MOST URGENT` goes back to AUTO on the oldest request;
- with the `Follow the most urgent session automatically` checkbox off, the app starts on the overview (`SYSTEM OPERATIONAL`, or `ATTENTION REQUIRED` with requests or errors) and the button pins the session without going back to AUTO.

## Known limits

- Antigravity: permission requests are not detected (only `ask_question` makes a question wait); sign-in and API key states are not told apart from transient errors; count-only buckets and windows other than 5 hours and weekly do not appear; whether CLI and IDE share the same quota is not verified. The hooks apply to new conversations after `xeneon-ai-dashboard-hook setup --only antigravity`.
- Codex: quota shows only the `codex` bucket and the 5 hour and 7 day windows; other buckets and windows do not appear.
- Codex: without the hooks (`xeneon-ai-dashboard-hook setup --only codex`, then `/hooks` in Codex) sessions come only from the rollouts and permission requests are not detected. Codex questions (`request_user_input`) never go through the hooks.
- For sessions listed by `claude agents` the state comes from there and updates on every read. For a session known only from the hooks, after you approve a permission the row stays yellow ("Waiting for approval") until the approved tool finishes and Claude moves to the next tool or stops: for a slow command (tests, build) this can take minutes.
- Claude's request text (questions, plans, commands, messages, error details) arrives only while the app is open and stays only in memory: with the app closed, or after a restart, the detail of a request seen before shows only the tool ("Tool: Bash"), or "The content is available in the source app". Sandbox network access requests show only the notification message.
- If another copy of the app is already receiving the request text, or the data folder path is too long for a socket (over 103 bytes), this copy works without request text and the detail shows only the tool.
- A permission request or a question known only from the hooks, unanswered, turns *Idle* after 12 hours without events from that session.
- Subagent activity does not end a permission wait of the main session.
- Claude limits show "—" and "Not available" when the status line does not provide them: in that case only the actual tokens of the last 5 hours are shown, never estimated percentages.
- Claude BURN: the line has a resolution of a few minutes, because the limits API is read every 5 minutes and at the end of each Claude turn (at most once a minute).
- Antigravity BURN: the line may look stepped; that is expected, to be verified live.
- Context usage: not shown anywhere, because no source provides it.
- Answer preview: left out for privacy. To read it you go to the session's app.
- Event log ("Recent activity" and ticker): lives only in memory. At launch it is rebuilt from the last 512 KB of the hook log (`hook-events.jsonl`, plus the rotated file when needed), skipping unreadable lines. The rebuild starts from scratch, so for a session started before that slice it may add a first row (for example "Working") that would not have appeared live.
- Sessions that come only from `claude agents` have no history after a restart: the log restarts from the first observed change. For sessions also known to the hooks, only the process end is recorded from `claude agents`; an event seen only by `claude agents` may arrive late, by up to the read interval (2 s with the window visible, 15 s hidden).

## License

[MIT](LICENSE). The bundled fonts keep their own licences (see [Fonts and licences](#fonts-and-licences)).
