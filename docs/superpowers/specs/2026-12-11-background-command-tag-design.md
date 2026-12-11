# A Claude session with a command still running in the background — short design

## Why

A Claude session that ends its turn after starting a Bash command with `run_in_background` shows "Answer ready" while
the command (an `xcodebuild`, a CI watch) keeps working; Claude resumes on its own when the command ends. Neither
`claude agents` (status `idle`) nor the hooks (a plain `Stop`) say so. Mauro: the row should say it.

## Decision (Mauro, option A)

The state stays what it is ("Answer ready", a wait, idle): Claude really waits for the user and can be answered. The
row adds a tag, "background task", while such a command runs and the session is not working.

## Detection: the processes (chosen over the transcript)

- The Bash tool runs every command as a child of the session's `claude` process: the user's shell with
  `-c source <home>/.claude/shell-snapshots/…`. A direct child of the session pid (known from `claude agents`) whose
  arguments contain `/.claude/shell-snapshots/` is a Bash tool command still running.
- Only that marker is checked: the rest of the command line is never stored, logged or shown.
- Other children are not counted: Claude Code's own git watcher (`/bin/sh -c exec 3<&0; …`), MCP servers.
- Rejected: the transcript. A background start is a structured field, but its end is only in the text of a
  notification; reading it would break the rule of reading only record types and timestamps.
- Not covered: a background subagent (`Agent` with `run_in_background`) runs inside the `claude` process, with no
  child of its own.

## Design

- `ClaudeAgentEntry.hasBackgroundCommand` is filled by the agents poller after each read (one `proc_listchildpids`
  and one `KERN_PROCARGS2` read per child, every poll: 2 s visible, 15 s hidden).
- `SessionSnapshot.runsBackgroundCommand` (optional, so saved views decode) carries it through the reconciler and the
  merger; a departed process clears it.
- `SessionSnapshot.showsBackgroundCommand`: set, process alive, state not working. The row shows the tag next to
  "process ended" / "stale data".
