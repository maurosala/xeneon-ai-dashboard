# A quota window the plan does not have — short design

## Why

Codex's `self_serve_business_prolite` plan has a weekly limit only: `account/rateLimits/read` sends `primary` =
the 10080-minute window and `secondary: null`. The card and the `quota` command show the missing 5-hour window as
"Not available" / `unavailable`, which reads as missing data. Mauro asked to tell the two apart.

## Goal

A window the provider's own fetch says the plan does not have shows as "no limit on this plan"; a window whose data
is missing still shows as "Not available".

## Non-goals

- Claude (Anthropic API) and Antigravity (`agy usage`) are left as they are: no case of theirs is known.
- Passive snapshots (Codex rollout, Claude status line) never mark a window as not offered: they may simply omit it.

## Approaches

- **Chosen: the reading records which windows the plan lacks.** The Codex app-server snapshot knows when no window
  of 300 minutes is present at all (as opposed to one present but unreadable: no `resetsAt`). That fact is stored
  with the reading and drives a new display state.
- Infer it at display time from "a fresh provider fetch without that window". Dropped: a 300-minute window that was
  present but unreadable would be shown as "no limit", which is false.

## Design

- `ProviderLimits` gets an optional `windowsNotOffered: [LimitWindowKind]?` (Codable, `nil` in rows saved before;
  `LimitWindowKind` becomes Codable). Only `CodexRateLimitsSnapshot.providerLimits(observedAt:)` sets it: a kind
  is "not offered" when neither `primary` nor `secondary` has that window's duration (300 / 10080 minutes).
- `LimitDisplay` gets `.notOffered`. `DashboardStateBuilder.display` returns it for a missing window listed in
  `windowsNotOffered`; every other rule is unchanged. No percentage; `hasReading` is false, so the 5H/7D choice falls
  back to the window that has a reading, as today.
- Card: value "—", note "No limit on this plan" (instead of "Not available"), bar filled as the other window's, in the provider colour (since 2026-12-18; empty before).
- `quota` command: status `notOffered` (JSON), text `no limit on this plan`. README (EN/IT) status list updated.
- The rollout reading (passive) is untouched; the fresh fetch already wins over it.

## Left to the builder

File placement, test names, the exact card copy constant name.
