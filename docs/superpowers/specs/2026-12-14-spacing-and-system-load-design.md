# Uniform spacing and the Mac's CPU / memory in the top bar

Approved by Mauro on 2026-12-14 (spacing "20 / 12 / 16", "CPU % + memory pressure").

## Why

The console's distances were picked zone by zone: 36 pt left and right of the zones but 18 above and 10.4 below,
30 between the columns but 6.5 between the quota cards and 6 between the session rows, a quota card padded 18.2 × 13
and the detail 26. The eye reads the difference: wide side margins, a detail card far from the right edge and close
to the ticker, cards that are not evenly apart.

The top bar has free room between the pills and STATISTICS, and the agents the dashboard watches run builds and tests
that load the Mac: its CPU and memory belong next to them.

## Spacing (base points, 2560 × 720 at scale 1)

| | before | after |
|---|---|---|
| Zones ↔ window edge, left and right (top bar and ticker padding too, so their text lines up) | 36 | **20** |
| Top bar ↔ zones | 18 | **20** |
| Zones ↔ ticker bar | 10.4 | **20** |
| Between the columns | 30 | **12** |
| Between the quota cards | 6.5 | **12** |
| Between the session rows | 6 | **12** |
| Quota card padding | 18.2 × 13 | **16 × 16** |
| Detail card padding | 26 × 26 | **16 × 16** |
| Section label ↔ its cards | 16 | **12** (the card gap) |
| Least gap between a quota card's rows | 7.8 | **5.2** |

The last two keep the three quota cards within the Edge's 720 pt with Antigravity's model groups: with the first six
changes alone its card was cut at the bottom. The rows of a card spread over any spare height, so the 5.2 shows only
when the column is full.

Session rows keep their compact vertical padding (5): only their distance changes. On the Edge about ⅔ of a row less
is visible; the list already scrolls.

## CPU and memory

- A readout before STATISTICS: `CPU 23%  ·  MEM 41%`, mono, the secondary text colour while normal.
- CPU: share of all cores busy (user + system + nice ticks) between two reads of `host_statistics(HOST_CPU_LOAD_INFO)`.
  Amber from 80 %, red from 95 %. No value until the second read.
- MEM: memory pressure, `100 − kern.memorystatus_level` (the free share `memory_pressure` reports), coloured by
  `kern.memorystatus_vm_pressure_level`: 1 normal, 2 warning (amber), 4 critical (red). Not "GB used": macOS keeps
  that high with caches.
- Read every 2 s while the window is visible and the displays awake, never otherwise (`AnimationGate` presence). Local
  only: no file, no network, no log.
- Not shown in the compact top bar (when the full bar does not fit), nor in the snapshots without a sample.

## Left to the builder

Names, file split, where the thresholds live (the levels are logic: `DashboardCore`, tested).
