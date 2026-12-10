# Console Restyle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the dashboard the look of Mauro's Stitch mockups at mockup size ×1.3 and add a quota-burn sparkline to every provider card, without losing any revision 2 behaviour.

**Architecture:** This is a restyle on the existing structure (approach 1 of the spec).
- **`DashboardCore` gains three tested pieces:**
  - quota samples with the burn rate;
  - ticker items coloured by state;
  - the quota column's locked height.
- **`EdgeDashboard`:** the HUD components are replaced by new console components, one zone per task, and each task ends with renders checked against the mockups.
- **Motion:** it still goes through `MotionLayer` (Core Animation).

**Tech Stack:** Swift 6.4 with strict concurrency, SwiftUI and AppKit, SwiftPM, Swift Testing, SQLite through the existing `SQLiteConnection`. No dependencies.

**Spec:** `docs/superpowers/specs/2026-12-10-console-restyle-design.md`. Mockups: `~/Downloads/code copy.html` (detail) and `~/Downloads/code.html` (statistics). Size reference: `.superpowers/brainstorm/51953-1796916992/content/height-v2.html`. The brainstorm folder is git-ignored, so read it from that path.

## Global Constraints

**Language and copy**
- The UI copy is in English; the README and docs are in Italian.
- Exact copy:
  - `BURN`
  - `%/h`
  - `—`
  - `● SYNCED`
  - `● STALE · <PROVIDERS>`, provider names joined by ` · `
  - `5H NOT YET USED`, which already exists
  - `OPEN SESSION · <app>`, which already exists

**Base sizes**
- Base sizes, at 2560×720 and scale 1, are the mockup's CSS px × 1.3. Examples:
  - session title 19.5;
  - labels 14.3;
  - quota percentage 31;
  - detail title 23.4;
  - card radius 15.6;
  - grid step 28 × 1.3 = 36.4.
- Fine-tune them by eye on the 2560×720 render. Text never goes below these sizes.

**Palette** (`Theme.Palette`, semantic names kept)

| Token | Value |
|---|---|
| Background | `#0E1416` |
| Bars (top bar, ticker) | `#090F11` |
| Card surface | `#1A2122` at 60% |
| Followed card | `#242B2D` at 78% |
| Border | `#3C494C` at 50% |
| Primary text | `#DDE4E5` |
| Secondary text | `#BBC9CD`; under "Aumenta contrasto" `#DDE4E5` |
| Working | `#22D3EE` |
| Ready | `#34D399` |
| Waiting | `#FBBF24` |
| Error | `#FB7185` |
| Claude | `#FF7A45` |
| Codex | `#A78BFA` |
| Antigravity | `#38BDF8` |
| Grid | `#3C494C` at 14% |

**Fonts**

| Font | Used for |
|---|---|
| Space Grotesk 600/700 | Mac name, session titles, provider names, big values |
| Space Mono 400/700 | Labels, states, tags, times, ticker, technical fields |
| Ubuntu 400/500 | Long text: reason, question, plan |

- Labels and states are uppercase. Session titles stay as written.
- The fonts are bundled: the app never downloads them. The `.ttf` files and their licence texts are added to the repo by the controller before Task 3, after Mauro's OK.

**Layout**
- Window minimum content size is 500×720; the first-launch size is 1440×720.
- Wide layout split is 25/50/25 (`Theme.Split.wideQuotas` = 0.25, `wideDetail` = 0.25).

**Motion**
- Only in Live: the pulse of "waiting" and "working" dots, the NEW glow, event transitions and ticker scrolling.
- In Static or with "Riduci movimento": nothing moves.
- All motion goes through `MotionLayer`. The rotating ring goes.

**Privacy**
- No prompts or request texts on disk or in logs.
- Antigravity transcripts are never read.
- `quota_samples` stores only provider, window, percentage and time.
- Never write any `defaults` domain. Preview `@AppStorage` uses the `register`-only suite.

**Unchanged**
- Revision 2 behaviour stays as it is: priority, AUTO/MANUAL, NEW, ERRORS, overview, Activity Stream, TECHNICAL / RECENT ACTIVITY, provider filter by card tap, limit choice per card, VoiceOver labels and values.

**Every commit**
- `swift build` and `swift build -c release` with 0 warnings.
- `swift test` green.
- Ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

**Subagents must never**
- touch `~/.claude`, `~/.codex`, `~/.gemini`, `~/Applications`, `/Applications`, `~/Library/LaunchAgents`, `~/Library/Application Support/EdgeDashboard` or the keychain;
- run `install.sh`/`uninstall.sh`, `launchctl` or `brew`;
- run real `claude`/`codex`/`agy`;
- download anything.

## Review Focus

1. **The Edge, 2560×720, with Antigravity showing two model groups.** All three cards fit without scrolling, at least at their minimum heights. Test: the `-antigravity-groups` wide render, plus the `QuotaColumnFit` minimum-heights test in Task 5.
2. **A quota window that resets between two samples** (used% drops from 80 to 3). The burn rate shows 0 for that interval, never negative and never a spike. Test: Task 1, `resetIntervalCountsAsZero`.
3. **Static mode.** No dot pulses and the ticker stands still. Test: the `-still` render in Task 4, plus checking that `StatusDot` takes `\.stopsMotion`.
4. **Bundled fonts missing**, for example in a dev build without `resources/fonts`. The app starts with system fonts and logs one fixed line. Test: Task 3, `missingFontDirectoryReportsFailure`.
5. **One or two providers visible.** The cards share the locked height. Test: Task 5, `twoCardsShareLockedHeight`.

---

### Task 1: Quota samples and burn rate (Core, pure)

**Files:**
- Create:
  - `Sources/DashboardCore/Types/QuotaSample.swift`
  - `Sources/DashboardCore/State/QuotaBurn.swift`
  - `Sources/DashboardCore/Formatting/BurnFormatter.swift`
- Modify: `Sources/DashboardCore/Constants/AppConstants.swift` (burn constants)
- Test:
  - `Tests/DashboardCoreTests/QuotaBurnTests.swift`
  - `Tests/DashboardCoreTests/BurnFormatterTests.swift`

**Interfaces**
- **Produces:**
  - `public struct QuotaSample: Equatable, Sendable { provider: Provider; window: LimitWindowKind; usedPercent: Double; observedAt: Date }` (public memberwise init).
  - `public enum QuotaSampleFilter { static func accepts(_ sample: QuotaSample, after last: QuotaSample?) -> Bool }`.
  - `public struct QuotaBurn: Equatable, Sendable { current: Double?; buckets: [Double?] }`. Rates are in % per hour, and `buckets` is oldest first, `burnBucketCount` long.
  - `public static func QuotaBurn.make(samples: [QuotaSample], now: Date) -> QuotaBurn`. `samples` belong to one provider and one window, in any order.
  - `public enum BurnFormatter { static func rate(_ value: Double?) -> String }`.
- **AppConstants:**
  - `burnCurrentSpan` = 30 min;
  - `burnChartSpan` = 3 h;
  - `burnBucketSpan` = 10 min;
  - `burnBucketCount` = 18;
  - `quotaSampleRetention` = 24 h;
  - `quotaSampleDuplicateSpan` = 60 s.

**Algorithm** (the tests pin it)
- Sort the samples by `observedAt`.
- Each consecutive pair is an interval with rate = max(0, used₂ − used₁) / Δhours. A drop is a reset and counts as rate 0.
- **`current`:**
  - the time-weighted mean of the interval rates over the overlap with [now − 30 min, now];
  - `nil` when fewer than 2 samples fall inside [now − 30 min, now].
- **Buckets:**
  - bucket *i* covers [now − 3 h + i·10 min, + 10 min);
  - its value is the time-weighted mean of the interval rates overlapping it;
  - it is `nil` when no sample's `observedAt` falls inside the bucket. A gap stays a gap, not a zero.
- **`accepts`** is true when:
  - `last` is nil; or
  - `sample.observedAt > last.observedAt`, and not (equal `usedPercent` and `observedAt − last.observedAt < 60 s`).

- [ ] **Step 1: Write failing tests** in `QuotaBurnTests`. Use a fixed `now` = `Date(timeIntervalSince1970: 1_800_000_000)` and samples at whole minutes before it.
  - `steadyBurnGivesCurrentRate`: used 10, 15, 20 at now−30 m, −15 m, −0 m → `current == 20` (%/h).
  - `resetIntervalCountsAsZero`: used 80 at −20 m, 3 at −10 m, 8 at −0 m → `current == 15`. The time-weighted mean of 0 over 10 min and 30 over 10 min; never negative.
  - `fewerThanTwoRecentSamplesGivesNoCurrent`: one sample at −5 m and one at −40 m → `current == nil`.
  - `bucketsAreOldestFirstWithGapsAsNil`: samples only in the last 20 minutes → `buckets.count == 18`, `buckets[0...15]` all nil, `buckets[16]` and `buckets[17]` not nil.
  - `unsortedInputIsSorted`: the same samples shuffled give the same `QuotaBurn`.
  - `filterRejectsOlderAndNearDuplicates`, three cases:
    - an older sample → false;
    - same percent 30 s later → false;
    - same percent 90 s later → true.

  In `BurnFormatterTests`, `formatsRates`:
  - `rate(nil) == "—"`;
  - `rate(0) == "0%/h"`;
  - `rate(0.42) == "0.4%/h"`;
  - `rate(9.96) == "10%/h"`;
  - `rate(12.3) == "12%/h"`.

  The rule: below 9.95 one decimal with a trailing ".0" dropped; otherwise whole numbers.
- [ ] **Step 2: Run** `swift test --filter "QuotaBurnTests|BurnFormatterTests"`. Expected: compile failure, because the types are missing.
- [ ] **Step 3: Implement** the types, constants and the algorithm above.
- [ ] **Step 4: Run** the same filter. Expected: PASS. Then run the full `swift test`.
- [ ] **Step 5: Commit** `feat(core): quota burn rate from quota samples`.

### Task 2: Store the samples and put burn in the state (Core)

**Files:**
- Modify:
  - `Sources/DashboardCore/Constants/UsageStoreSQL.swift` (new table, insert, select, prune)
  - `Sources/DashboardCore/Storage/UsageStore.swift`
  - `Sources/DashboardCore/State/DashboardEngine.swift`
  - `Sources/DashboardCore/Types/DashboardState.swift`
- Test:
  - `Tests/DashboardCoreTests/UsageStoreTests.swift` (or the file holding the store tests)
  - `Tests/DashboardCoreTests/DashboardEngineTests.swift`

**Interfaces**
- **Consumes:** Task 1 types.
- **Produces:**
  - SQL: `CREATE TABLE IF NOT EXISTS quota_samples(provider TEXT NOT NULL, window TEXT NOT NULL, used_percent REAL NOT NULL, observed_at REAL NOT NULL); CREATE INDEX IF NOT EXISTS quota_samples_at ON quota_samples(observed_at);`. It is added to `createSchema`, so existing databases gain the table.
  - `UsageStore.insertQuotaSample(_ sample: QuotaSample, pruningBefore cutoff: Date) throws`: inserts the sample, then deletes the rows with `observed_at < cutoff`.
  - `UsageStore.quotaSamples(since: Date) throws -> [QuotaSample]`.
  - `DashboardState.burn: [Provider: [LimitWindowKind: QuotaBurn]]`, empty by default, plus `func withBurn(_:) -> DashboardState`.
- **Engine:**
  - At `open`, it loads the last 24 h of samples into memory, keyed by provider and window.
  - In `state(figures:now:)`, for each provider in the built state's `limits` and each window (`.fiveHour`, `.weekly`):
    - when the display is `.official(used, _)` and `observedAt` is non-nil, it builds a `QuotaSample`;
    - if `QuotaSampleFilter.accepts` it against the in-memory last sample, it appends and persists it with cutoff = now − 24 h;
    - a store error is logged with a fixed line and never thrown out of `state`.
  - It then attaches `burn` computed with `QuotaBurn.make` from the in-memory samples.
  - Only `.official` readings count: `.estimated`, `.resetSinceObserved`, `.notYetUsed` and `.unavailable` add nothing.
  - For Antigravity this is the primary group, which is `ProviderLimitDisplay.fiveHour`/`.weekly`.

- [ ] **Step 1: Write failing tests:**
  - **Store, `quotaSamplesRoundTripAndPrune`:** insert three samples, the oldest at now − 25 h, with cutoff now − 24 h. `quotaSamples(since: .distantPast)` returns the two newer ones.
  - **Engine, `officialReadingsBecomeBurn`:** an in-memory engine. `storeLimits` is called twice for Claude, 10 minutes apart, with used 10 then 20, and `observedAt` advancing. The state's `burn[.claude]?[.fiveHour]?.current` is non-nil.
  - **Engine, `estimatedReadingAddsNoSample`:** a reading older than `staleLimitsAge` adds no sample, so `burn[.claude]?[.fiveHour]?.current == nil`.
- [ ] **Step 2: Run** `swift test --filter "quotaSamples|Burn|estimatedReading"`. Expected: FAIL.
- [ ] **Step 3: Implement** the table, store methods, state field and engine recording as specified.
- [ ] **Step 4: Run** the filter, then the full `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(core): persist quota samples and expose burn`.

### Task 3: Fonts, palette, window and split

**Prerequisite (controller):** with Mauro's OK, the controller downloads these files from `github.com/google/fonts` (`ofl/spacegrotesk`, `ofl/spacemono`, `ufl/ubuntu`) into `resources/fonts/`:
- Space Grotesk as static instances (`SpaceGrotesk-SemiBold.ttf`, `SpaceGrotesk-Bold.ttf`). Google Fonts ships only the variable `SpaceGrotesk[wght].ttf`. Take the static files from the upstream OFL repository `github.com/floriankarsten/space-grotesk` (`fonts/ttf/static/`). If only the variable file is available, use it, and the implementer selects the weight with `.weight(_:)` on `Font.custom`.
- `SpaceMono-Regular.ttf`
- `SpaceMono-Bold.ttf`
- `Ubuntu-Regular.ttf`
- `Ubuntu-Medium.ttf`
- `OFL-SpaceGrotesk.txt`, `OFL-SpaceMono.txt`, `UFL.txt`

The controller commits them before dispatching this task. The implementer never downloads anything.

**Files:**
- Create:
  - `Sources/EdgeDashboard/Services/FontRegistry.swift`
  - `Sources/DashboardCore/Formatting/FontDirectoryLocator.swift` (pure path logic, tested)
- Modify:
  - `scripts/build-app.sh` (copy `resources/fonts/*` to `Contents/Resources/Fonts/`)
  - `Sources/EdgeDashboard/Services/AppDelegate.swift` (register at launch)
  - `Sources/EdgeDashboard/Services/PreviewRenderer.swift` (register before rendering)
  - `Sources/EdgeDashboard/Constants/Theme.swift` (`Palette` values, `FontName`, `Font` helpers)
  - `Sources/EdgeDashboard/Constants/ShellSettings.swift` (`windowMinContentSize` 500×720, `windowDefaultSize` 1440×720)
  - `Sources/EdgeDashboard/Constants/ThemeSessions.swift` (`wideQuotas` 0.25, `wideDetail` 0.25)
  - the README "Installazione" section (licences)
- Test: `Tests/DashboardCoreTests/FontDirectoryLocatorTests.swift`

**Interfaces**
- **Produces:**
  - `public enum FontDirectoryLocator { static func candidates(bundleResources: URL?, executable: URL) -> [URL] }`. In order:
    1. `bundleResources/Fonts`;
    2. then, walking up at most 6 parents of `executable`, each `<parent>/resources/fonts`. This covers `swift run` and `.build/…/EdgeDashboard --render-preview`.
  - `@MainActor enum FontRegistry { static func registerBundledFonts(log: (String) -> Void) -> Bool }`:
    - registers every `.ttf` of the first existing candidate with `CTFontManagerRegisterFontsForURL(url, .process, nil)`;
    - on failure or when nothing is found it logs the fixed line `fonts: bundled fonts unavailable, using system fonts` and returns false.
  - `Theme.FontName`: `display` = `"SpaceGrotesk-SemiBold"` / `"SpaceGrotesk-Bold"`, `mono` = `"SpaceMono-Regular"` / `"SpaceMono-Bold"`, `body` = `"Ubuntu-Regular"` / `"Ubuntu-Medium"`. Verify the PostScript names with `mdls -name com_apple_ats_name_postscript <file>` and use the real ones.
  - `Font.hudDisplay(size:scale:)` and `Font.hudMono(size:scale:weight:)` switch to the bundled faces through `Font.custom(_:fixedSize:)`. If a face is not registered, SwiftUI falls back to the system font.
  - New `Font.consoleBody(size:scale:weight:)`.
- **Palette:** the `Theme.Palette` values become the Global Constraints table. Names that no longer mean anything (`scanlineShade`, `backgroundGlow`, `hotBracket`) stay until Task 8 deletes their users.

- [ ] **Step 1: Write the failing test** `candidatesPreferBundleThenRepo`:
  - bundle `/A.app/Contents/Resources` and executable `/r/.build/arm64/debug/EdgeDashboard` → first `/A.app/Contents/Resources/Fonts`, then `/r/.build/arm64/debug/resources/fonts`, `/r/.build/arm64/resources/fonts`, `/r/.build/resources/fonts`, `/r/resources/fonts`, …, 7 URLs at most;
  - with a nil bundle → it starts with the repo walk.

  Also `missingFontDirectoryReportsFailure`. This one lives in the app, so it is not a unit test: verify it in Step 4 by running the preview with the fonts directory temporarily renamed. Expected: one log line, renders still written.
- [ ] **Step 2: Run** `swift test --filter FontDirectoryLocatorTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the locator, registry, palette, fonts, window sizes, split and build-script copy.
- [ ] **Step 4: Verify:**
  1. `swift test` and `swift build` / `swift build -c release`, 0 warnings.
  2. `swift run EdgeDashboard --render-preview /private/tmp/<scratch>/t3`. View `dashboard-2560x720.jpg`: new colours and fonts on the old HUD shapes is expected at this stage.
  3. Run `scripts/build-app.sh`, which only builds into `dist/` and is allowed, then check `dist/EdgeDashboard.app/Contents/Resources/Fonts/` lists the files.
  4. The renamed-directory fallback check from Step 1.
- [ ] **Step 5: Commit** `feat(app): bundled fonts, console palette, 720 minimum height`.

### Task 4: Console components and background

**Files:**
- Create under `Sources/EdgeDashboard/Views/Components/`:
  - `ConsoleCard.swift`
  - `StatusPill.swift`
  - `ProviderTag.swift`
  - `StatusDot.swift`
  - `FieldBox.swift`
  - `Sparkline.swift`
  - `GridBackground.swift`
- Create: `Sources/EdgeDashboard/Constants/ThemeComponents.swift` (their base sizes)
- Modify:
  - `Sources/EdgeDashboard/Views/SectionLabel.swift` (dash plus Space Mono label, optional trailing value)
  - `Sources/EdgeDashboard/Views/DashboardScreen.swift` (`GridBackground` replaces `HUDBackground`)

**Interfaces**
- **Produces** (base sizes ×1.3 of the mockup; all take `scale: CGFloat`):
  - `ConsoleCard`: `.consoleCard(_ tone: CardTone, scale:)`, where `enum CardTone { case neutral, state(Color), followed(Color) }`.
    - Radius 15.6, 1 px border.
    - Surface and border from the palette.
    - `followed` uses a full-colour border and a glow of radius 16 × 1.3 at 22%.
    - Under "Aumenta contrasto" (`\.increaseContrast`) the border goes to 80% and the surface to 85%.
    - The opaque surface under "Riduci trasparenza" follows today's `GlassPanel` handling. Read `GlassPanel.swift` for the `reduceTransparency` / `isFullyOpaque` inputs and keep them.
  - `StatusPill(text: String, color: Color, isProminent: Bool = false, scale:)`: capsule with a dot, Space Mono 700 at 14.3. `isProminent` gives a solid border and a glow (NEEDS YOU when above zero).
  - `ProviderTag(provider: Provider, scale:)`: radius 5.2, colour-tinted fill at 15% and border at 40%, Space Mono 700.
  - `StatusDot(color: Color, pulses: Bool, scale:)`: diameter 11.7 with a glow. When `pulses` and not `\.stopsMotion`, it pulses through `MotionLayer(motion: .pulse, …)`.
  - `FieldBox(text: String, tint: Color?, scale:)`: dark box (`#090F11` at 75%), radius 10.4, Space Mono 17.
  - `Sparkline(values: [Double?], color: Color, scale:)`:
    - a polyline across the width, with `nil` breaking the line;
    - a value scale from 0 to max(values, 1);
    - an empty or all-nil input draws a flat baseline only.
  - `GridBackground`: background colour plus 36.4-pt grid lines at 14% of `#3C494C`. The background-style settings (solid/translucent, opacity, blur) keep working exactly as in `DashboardScreen` today.

- [ ] **Step 1: Implement** the components, the `ThemeComponents` sizes, `SectionLabel` and `GridBackground`. Do not add a preview gallery. `SectionLabel` and the background use the new components right away, so the render shows them; the other components are first used from Task 5 onward.
- [ ] **Step 2: Verify:** `swift test`, 0-warning builds, and render. In `dashboard-2560x720.jpg` the grid background and the new section labels show. In `dashboard-1280x360-still.jpg` nothing in motion is captured mid-phase.
- [ ] **Step 3: Commit** `feat(app): console components and grid background`.

### Task 5: Quota cards with burn and locked column height

**Files:**
- Create:
  - `Sources/DashboardCore/State/QuotaColumnFit.swift`
  - `Sources/EdgeDashboard/Views/Console/QuotaBurnBox.swift`
  - `Sources/EdgeDashboard/Views/Console/QuotaColumnLayout.swift`
- Modify:
  - `QuotaZone.swift`
  - `QuotaCard.swift`
  - `QuotaCardHeader.swift`
  - `QuotaRingSection.swift`
  - `QuotaSecondaryRow.swift`
  - `QuotaGroupRows.swift`
  - `ThemeConsole.swift` (`Theme.Quota`)
  - `PreviewData.swift` (sample burn for the previews)
  - `PreviewSettings.swift` (add `PreviewVariant(size: CGSize(width: 2560, height: 1000), suffix: "-tall")` and `PreviewVariant(size: ShellSettings.windowDefaultSize, suffix: "-default")`)
- Test: `Tests/DashboardCoreTests/QuotaColumnFitTests.swift`

**Interfaces**
- **Consumes:**
  - `DashboardState.burn` (Task 2);
  - `BurnFormatter.rate` (Task 1);
  - `ConsoleCard`, `StatusDot`, `Sparkline`, `SectionLabel` (Task 4).
- **Produces:**
  - `public enum QuotaColumnFit`:
    - `static func lockedHeight(column: CGFloat, window: CGFloat, scale: CGFloat) -> CGFloat` = `column − max(0, window − max(720, 720·scale))`, never below 0. The 720 is `AppConstants.layoutReferenceHeight`.
    - `static func cardHeights(minimums: [CGFloat], available: CGFloat, spacing: CGFloat) -> [CGFloat]`: each card gets its minimum plus an equal share of `available − Σminimums − spacing·(n−1)` when that is positive. Otherwise the minimums are returned unchanged, and the zone scrolls.
  - `QuotaColumnLayout: Layout`, used by `QuotaZone` in the wide and medium layouts:
    - it measures each card's minimum with `sizeThatFits` at the proposed width and zero height;
    - it lays the cards out with `cardHeights` inside `lockedHeight`, top-aligned;
    - the window height reaches it through a value the zone already has or one passed from `DashboardView`, `GeometryReader` at the root.

    The narrow layout keeps its natural heights and its horizontal `ViewThatFits`. `ZoneScroll` stays as the overflow fallback.
- **Card content, top to bottom:**
  1. **Header:** `StatusDot` (provider colour, no pulse) with the name in Space Grotesk 600 at 19.5 in the provider colour, and on the right the reading time with ⟳ (`hudMono` 14.3).
  2. **Middle row:** the ring (box 65, labelled with the chosen window "5H" or "7D"), then REMAINING, the percentage at 31 and the reset line, then `QuotaBurnBox`.
  3. **Divider**, then the secondary row: "7D" with a 10-segment bar, percentage and reset.
  4. **Antigravity group rows**, unchanged in content.

  Today's states (awaiting, error, signed out, hidden, not yet used) keep their copy. The tap-to-filter outline and the limit choice stay.
- **`QuotaBurnBox(burn: QuotaBurn?, color: Color, scale:)`:**
  - the label `BURN` and on its right `BurnFormatter.rate(burn?.current)` in the provider colour;
  - below it, `Sparkline(values: burn?.buckets ?? [], …)` at height 39;
  - the burn shown is `state.burn[provider]?[selectedLimit]`.

- [ ] **Step 1: Write failing tests** in `QuotaColumnFitTests`:
  - `edgeHeightKeepsColumn`: `lockedHeight(column: 600, window: 720, scale: 1) == 600`.
  - `tallerWindowKeepsCardsAt720`: `lockedHeight(column: 880, window: 1000, scale: 1) == 600`.
  - `smallScaleWindowFillsAt720`: `lockedHeight(column: 640, window: 720, scale: 0.6) == 640`.
  - `scaledUpWindowGrows`: `lockedHeight(column: 1300, window: 1440, scale: 1.6) == 1300 − (1440 − 1152)`.
  - `leftoverSharedEqually`: `cardHeights(minimums: [100, 100, 140], available: 400, spacing: 10) == [110, 110, 150]`.
  - `twoCardsShareLockedHeight`: `cardHeights(minimums: [100, 120], available: 400, spacing: 10) == [185, 205]`.
  - `overflowKeepsMinimums`: `cardHeights(minimums: [200, 200, 200], available: 400, spacing: 10) == [200, 200, 200]`.
- [ ] **Step 2: Run** `swift test --filter QuotaColumnFitTests`. Expected: FAIL.
- [ ] **Step 3: Implement** `QuotaColumnFit`, `QuotaColumnLayout`, `QuotaBurnBox` and the card restyle; add the sample burn and the `-tall` variant.
- [ ] **Step 4: Verify:**
  1. `swift test` and 0-warning builds.
  2. Renders:
     - `dashboard-2560x720.jpg`: three cards reach the bottom of the column;
     - `dashboard-2560x720-antigravity-groups.jpg`: no scrolling, and Antigravity may be taller;
     - `dashboard-2560x1000-tall.jpg`: cards the same size as at 720, free space below;
     - `dashboard-1440x720-default.jpg`: the first-launch window, medium layout at scale 0.6, with cards filling the column;
     - `dashboard-500x720.jpg`: the minimum window, narrow layout.
  3. Compare the card with the mockup's card.
- [ ] **Step 5: Commit** `feat(app): quota cards restyled with burn sparkline and locked height`.

### Task 6: Session rows, groups and sessions zone

**Files:**
- Modify:
  - `SessionLine.swift`
  - `SessionLineParts.swift`
  - `SessionsZone.swift`
  - `ActivityZone.swift`
  - `ActivityRow.swift`
  - `ThemeSessions.swift`
  - `PhaseEffects.swift` (the waiting pulse moves to the row's `StatusDot` and a soft border glow; the row-wide pulse glow goes)

**Interfaces**
- **Consumes:** `ConsoleCard`, `StatusDot`, `ProviderTag` (Task 4).
- **Row layout:**
  - **Line 1:** `StatusDot`, pulsing for waiting or working, then the title in Space Grotesk 600 at 19.5.
  - **Line 2:** `ProviderTag`, then the NEW tag (amber fill, dark text, existing glow behaviour kept), then the state label in Space Mono 700 at 14.3 in the state colour, then the tool in Space Mono 14.3 secondary.
  - **Right:** age in Space Mono 14.3 in the state colour, plus the ◉ followed marker.
- **Card tone:**
  - the followed or pinned row uses `.followed(stateColor)`;
  - the others use `.state(stateColor)` with the border at 45%;
  - idle rows keep `Opacity.idleRow`.
- **Group headers:** ERRORS, ▸ RECENT ACTIVITY and ▸ INACTIVE AND ENDED (N) become Space Mono 700 labels between the cards. Their accessibility labels and values (revision 2 fix) stay. Activity rows use the same type scale.
- **`SessionsColumnLayout`**, where the list has priority, is unchanged.

- [ ] **Step 1: Implement** the row and group restyle.
- [ ] **Step 2: Verify:**
  1. `swift test` and 0-warning builds.
  2. Renders: `dashboard-2560x720.jpg` (rows), `-manual-alert` (NEW, ERRORS), `-activity` (stream open), `-pulse` (waiting dot at its pulse peak), `-filter-claude`, `-still` (no glow mid-phase).
  3. Row heights: with the sample data at 2560×720, at least 7 rows are visible, matching the approved mockup.
- [ ] **Step 3: Commit** `feat(app): two-line session cards`.

### Task 7: Top bar, ticker items and sync indicator, detail, overview and statistics

**Files:**
- Modify:
  - `Sources/DashboardCore/Formatting/ActivityLine.swift` (ticker items)
  - `Sources/EdgeDashboard/Views/Console/TopBar.swift`
  - `TopBarControls.swift`
  - `WindowModeItems.swift`
  - `Sources/EdgeDashboard/Views/HUD/TelemetryTicker.swift`
  - `DashboardView.swift` (ticker inputs)
  - `DetailPanel.swift`
  - `DetailParts.swift`
  - `RequestDetail.swift`
  - `RequestTextFacts.swift`
  - `SessionDetail.swift`
  - `TechnicalSection.swift`
  - `OverviewDetail.swift`
  - `StatisticsDetail.swift`
  - `TokenChart.swift`
  - `CopyConsole.swift`
- Test: `Tests/DashboardCoreTests/ActivityLineTests.swift`

**Interfaces**
- **Produces (Core):**
  - `public enum TickerTone: Equatable, Sendable { case working, needsYou, ready, error, quiet }`;
  - `public struct TickerItem: Equatable, Sendable { time: String?; provider: String?; word: String; tone: TickerTone }`;
  - `ActivityLine.tickerItems(events:state:now:calendar:) -> [TickerItem]`. It holds the same events and the same counts fallback as `ticker`, which stays and returns the joined text (used for accessibility).
  - Mapping:
    - `.needsApproval`/`.needsAnswer` → `.needsYou`;
    - `.answerReady` → `.ready`;
    - `.startedWorking`/`.toolChanged` → `.working`;
    - `.failed` → `.error`;
    - `.idle`/`.ended` → `.quiet`.
  - Counts fallback: one item per count (`time` and `provider` nil), with the tones working, needsYou and ready.
- **Ticker:**
  - Each item is drawn as `time // PROVIDER WORD`: time and separators in secondary text, the provider and word in the tone colour.
  - It is one rendered copy, so `MotionLayer` scrolling and the Still truncation keep working.
  - On the right, outside the scrolling area: `● SYNCED` in the ready colour when `StaleDataIndicator.providers(in:now:)` is nil; otherwise `● STALE · CLAUDE · CODEX` in the waiting colour.
  - The top bar's stale note is removed. `Copy.staleProviders` is replaced by `Copy.syncStale(_:)` and `Copy.synced`.
- **Top bar:**
  - Mac name in Space Grotesk 600 at 23.4 with a working-colour `StatusDot`, no pulse.
  - `StatusPill`s for WORKING, NEEDS YOU (prominent when above 0), READY and ERRORS (only when above 0).
  - On the right, the buttons restyled as mockup buttons (radius 10.4, surface, border). The Statistics pressed state uses the working-colour border at 50% and a 10% fill.
- **Detail:**
  - Title row: title in Space Grotesk 600 at 23.4, with the `ProviderTag` on the right.
  - `StatusPill` with the state and the age.
  - Facts (Reason, Tool, Command, Folder…) are Space Mono 700 keys over `FieldBox` values. A request's tool and command use an amber-tinted border.
  - Question and plan text use `consoleBody`.
  - TECHNICAL and RECENT ACTIVITY are `ConsoleCard`s with their disclosure.
  - "OPEN SESSION · <app>" is a full-width bordered button at the bottom.
  - The header indicator "AUTO · SUPERVISING" and the SHOW MOST URGENT button keep their behaviour, with a working-colour label and an amber button.
- **Overview:** the same content; `ATTENTION REQUIRED` in waiting colour; counts as `StatusPill`s.
- **Statistics:**
  - `TokenChart` bars get a vertical gradient in the provider colour, from 25% to 100%, with today's bar outlined.
  - TODAY value in Space Grotesk 700 at 39 in the working colour.
  - TOP projects with a 4-pt progress bar under each row, in the provider colour of the project's top provider, or the working colour if unknown.

- [ ] **Step 1: Write failing tests** in `ActivityLineTests`:
  - `tickerItemsCarryTones`: events needsAnswer, answerReady, failed and startedWorking → tones `[.needsYou, .ready, .error, .working]`, newest first, with the time and provider strings equal to the parts of `ticker`'s text.
  - `tickerItemsFallBackToCounts`: no primary events → 3 items with tones `[.working, .needsYou, .ready]` and words containing the counts.
- [ ] **Step 2: Run** `swift test --filter ActivityLineTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the Core items, then the top bar, ticker, detail, overview and statistics restyle.
- [ ] **Step 4: Verify:**
  1. `swift test` and 0-warning builds.
  2. Renders to view:
     - `dashboard-2560x720.jpg`: detail of a request against the mockup's detail;
     - `-detail-plan`, `-detail-failure`;
     - `-overview` and `-overview-unavailable`: STALE indicator in the ticker, no note in the top bar;
     - `dashboard-1440x900-detail.jpg`: statistics against the stats mockup;
     - `-narrow-detail`, `-still`.
- [ ] **Step 5: Commit** `feat(app): top bar, ticker, detail and statistics restyled`.

### Task 8: Remove the HUD leftovers, rename, docs

**Files:**
- Delete what has no users left. Candidates:
  - `CornerBrackets`, `GlassPanel` (if fully replaced by `ConsoleCard`);
  - `HUDBackground` (scanlines, scan band, glow);
  - `HUDShapes` pieces (`RingTicks`, `RingSegments`, `Diamond` if unused);
  - `LayerMotion.rotation` and its `HUDCycle`;
  - unused `Theme.Palette` and `Theme.Opacity` entries.
- Rename `Font.hudDisplay`/`hudMono` and the `.hudDisplay`/`.hudMono` modifiers to `consoleDisplay`/`consoleMono`. Move the surviving `Views/HUD/*` files into `Views/Components/`.
- Modify:
  - `PreviewSettings.swift` (add `PreviewVariant(size: wide, suffix: "-contrast", …)` with `increaseContrast` true; add the field to `PreviewVariant` if missing);
  - `README.md` (Italian: new look, fonts and licences, BURN and its limits, the 720 minimum height, SYNCED/STALE, the 25/50/25 split; fix the revision 2 nits about `SYSTEM OPERATIONAL` at README :197/:293, the ledger's parked item);
  - the comments that still describe the HUD.

**Steps**
- [ ] **Step 1:** Delete and rename, using `grep -rn` to prove each symbol has zero users before deleting it.
- [ ] **Step 2: Verify:**
  1. `swift test` and 0-warning debug and release builds.
  2. A full render set, with `-contrast` viewed: secondary text brighter, no loss of state colour.
  3. `grep -rn "hudDisplay\|hudMono\|CornerBrackets\|scanline" Sources` returns nothing.
- [ ] **Step 3: Commit** `refactor(app): drop HUD leftovers, console naming, docs`.
