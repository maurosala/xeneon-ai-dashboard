# HUD Redesign ("B · Vivo") + Appearance Settings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restyle the dashboard as the holographic HUD of mockup variant B, with slow continuous animations, and add an "Impostazioni…" window for background (solid or translucent with blur, opacity) and animations (live or static).

**Architecture:**
- Pure, testable logic goes in DashboardCore:
  - animation timing and phase math;
  - the pause rule;
  - the telemetry text;
  - the appearance settings model, with defaults and clamping.
- The app target gets:
  - a new Theme and shared HUD primitives (glass panel with corner brackets, section label, background with grid and scan, telemetry ticker);
  - one root `TimelineView` clock, passed to the views through the environment;
  - restyled columns;
  - a translucent-capable window;
  - a settings window.
- The data flow, the layouts (3, 2 or 1 column) and the menu stay as they are.

**Tech Stack:** Swift 6.4 strict concurrency, SwiftUI and AppKit (`NSVisualEffectView`), Swift Testing. No new dependencies.

**Spec:** docs/superpowers/specs/2026-12-08-hud-redesign-design.md. The visual reference is `docs/mockups/hud-style-options.html`, variant **B · Vivo**. It extends §5 of docs/superpowers/specs/2026-12-08-edge-agent-dashboard-design.md.

## Global Constraints

- **Palette:**

  | Role | Value |
  |---|---|
  | Background | `#02070D`, with a radial glow of `#06283A` from the bottom center |
  | Grid lines | `#2FD8FF` at 10% |
  | Panel border | `#2FD8FF` at 35% |
  | Corner brackets | `#8FF3FF` with glow |
  | Claude | `#8FF3FF` |
  | Codex | `#A98BFF` |
  | Working | `#2FD8FF` |
  | Waiting | `#FF9A3C`, the only warm color, always with glow |
  | Idle | whole row at 50% opacity |
  | Primary text | `#DFF9FF` |
  | Secondary text | `#BEEBFF` at 55% |

- **Fonts:**
  - **DIN Alternate Bold** (system font) for names and large numbers.
  - **SF Mono** for labels, tags, metadata and times, in uppercase with wide tracking: labels about 0.3 em, tags about 0.24 em.
  - Sizes scale with `LayoutMetrics.scale`.
- **Animation timings, in seconds:**

  | Element | Period |
  |---|---|
  | Ring ticks (60) rotation | 24 |
  | Inner segments (6) rotation, reversed | 40 |
  | Waiting glow pulse | 1.8 |
  | Chart sweep, there and back | 7 |
  | Grid drift, one cell of 48 pt × scale | 30 |
  | Scan band falling | 6 |
  | Telemetry ticker, one full cycle | 40 |

- **Clock:**
  - One `TimelineView(.animation(minimumInterval: 1/30))` at the root.
  - If the measured CPU is over 5%, the fallback is 20 fps, through a constant.
  - No other timers drive animations.
- **Pause:** the clock is frozen at phase 0 (no redraws) when any of these is true:
  - the window is not visible (occlusion);
  - the screens are asleep;
  - `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` is on;
  - the setting is Animazioni = Statiche.
- **Narrow layout:** no telemetry ticker and no chart sweep.
- **Preview renderer:** `--render-preview` renders phase 0, solid background, at the existing sizes. The docs screenshots are regenerated.
- **Settings, all in UserDefaults:**

  | Setting | Values | Default |
  |---|---|---|
  | Background | Solid or Translucent | Solid |
  | Opacity | 0.30 to 1.00, clamped | 0.80 |
  | Blur | on or off | on |
  | Animations | Live or Static | Live |

  - Changes apply immediately to both window modes.
  - The window opens from the "Impostazioni…" menu item (⌘,).
- **Italian copy** lives in Copy.swift. Constants go in Constants/, types in Types/. No magic values, small files, logic out of views.
- **Safety:**
  - Never touch the installed app, the LaunchAgent, launchctl, ~/.claude, ~/.codex or ~/Library/Application Support/EdgeDashboard.
  - Never write to the defaults domain `com.maurosala.edge-dashboard`.
  - Manual runs use `.build/debug/EdgeDashboard`, with `EDGE_DASHBOARD_DATA_DIR` set to a scratch directory.

## Review Focus

1. **Waiting must stay the strongest signal.** With every animation running, an "aspetta te" row has to be the most salient element. Nothing else uses warm colors, and no other element pulses. Checked by the reviewer against the 2560×720 PNG plus one mid-pulse frame (Task 3).
2. **CPU while always on.** Target under 5% at idle on the Edge. Animations stop when the window is occluded, the screens sleep or reduce-motion is on. The pause rule has Core tests (Task 1); measured on the installed build by the controller.
3. **Readability when translucent.** A bright wallpaper behind the window at 30% opacity must not make text unreadable. The minimum is clamped to 30%, and the text keeps its glow. Checked with a manual screenshot over a white background (Task 4).
4. **Mode switches keep the appearance.** Switching between Edge and window, and entering or exiting full screen, must keep translucency and blur, and must not reset `isOpaque` or the background color. Switching to Edge while full screen must land on the Edge strip, not in a full-screen Space. Manual check in Task 4.
5. **Layouts.** At 600×900 and at the minimum window size, the rotating rings must not clip and the ticker must be hidden. Checked on the preview PNGs (Task 3).

---

### Task 1: Core — timing, phase, pause rule, telemetry, appearance model

**Files:**
- Create `Sources/DashboardCore/Constants/TelemetryCopy.swift` (see TelemetryLine below).
- Create `Sources/DashboardCore/Constants/HUDTiming.swift`, with the periods from the constraints table, the frame rate (30), the fallback frame rate (20) and the grid cell (48).
- Create `Sources/DashboardCore/Types/Appearance.swift`:
  - `public enum BackgroundStyle: String, CaseIterable, Sendable { case solid, translucent }`
  - `public enum AnimationStyle: String, CaseIterable, Sendable { case live, still }`
  - `public struct AppearanceSettings: Equatable, Sendable { background, opacity: Double, isBlurred: Bool, animation; static let standard }`, with `init` clamping opacity to 0.30…1.00.
- Create `Sources/DashboardCore/State/HUDPhase.swift`. `public struct HUDPhase: Equatable, Sendable { public init(elapsed: TimeInterval); static let still = HUDPhase(elapsed: 0) }`. Computed properties:
  - `tickRotationDegrees`;
  - `segmentRotationDegrees` (negative);
  - `pulse` (0…1, sinusoidal);
  - `sweepFraction` (0…1…0, triangle wave);
  - `gridOffsetFraction` (0..<1 of a cell);
  - `scanFraction` (0..<1);
  - `tickerFraction` (0..<1).
- Create `Sources/DashboardCore/State/AnimationPolicy.swift`: `public enum AnimationPolicy { public static func isAnimating(windowVisible: Bool, displaysAwake: Bool, reduceMotion: Bool, style: AnimationStyle) -> Bool }`.
- Create `Sources/DashboardCore/Formatting/TelemetryLine.swift`: `public enum TelemetryLine { public static func text(state: DashboardState, anthropicUpdatedAt: Date?, now: Date) -> String }`.
  - Format: `CLAUDE 5H 62% // CODEX 5H 12% // 2 IN ATTESA // 3 AL LAVORO // TOKEN OGGI 4,1M // ANTHROPIC 15:47`.
  - An unavailable limit shows `N/D`.
  - Without `anthropicUpdatedAt` the last segment is omitted.
  - Reuse `PercentFormatter`, `TokenFormatter` and the existing HH:mm formatter.
  - Core has no UI copy yet: put the words and separators of this line in a new `Sources/DashboardCore/Constants/TelemetryCopy.swift`.
- Test files: `Tests/DashboardCoreTests/HUDPhaseTests.swift`, `AnimationPolicyTests.swift`, `TelemetryLineTests.swift`, `AppearanceSettingsTests.swift`.

**Interfaces:**
- Consumes `DashboardState`, `ProviderLimitDisplay` / `LimitDisplay` and the formatters.
- Produces `HUDTiming`, `HUDPhase`, `AnimationPolicy`, `TelemetryLine`, `AppearanceSettings` / `BackgroundStyle` / `AnimationStyle`.

- [ ] **Step 1: Write the failing tests.**

```swift
@Test func phaseZeroIsAtRest() {
    let p = HUDPhase.still
    #expect(p.tickRotationDegrees == 0); #expect(p.segmentRotationDegrees == 0)
    #expect(p.sweepFraction == 0); #expect(p.gridOffsetFraction == 0); #expect(p.scanFraction == 0)
}
@Test func rotationsFollowTheirPeriods() {
    #expect(abs(HUDPhase(elapsed: 6).tickRotationDegrees - 90) < 0.001)        // 24 s per turn
    #expect(abs(HUDPhase(elapsed: 10).segmentRotationDegrees + 90) < 0.001)    // 40 s, reversed
    #expect(abs(HUDPhase(elapsed: 24).tickRotationDegrees) < 0.001)            // wraps
}
@Test func sweepIsATriangleWave() {
    #expect(abs(HUDPhase(elapsed: 3.5).sweepFraction - 1) < 0.001)             // 7 s there and back
    #expect(abs(HUDPhase(elapsed: 1.75).sweepFraction - 0.5) < 0.001)
}
@Test func pulseStaysInUnitRangeAndPeaksMidPeriod()                            // 0.9 s → 1
@Test func gridScanTickerWrap()                                                 // 30 s, 6 s, 40 s → back to 0

@Test func animatesOnlyWhenEverythingAllows()
// visible+awake+!reduce+live → true; flip each one to false → false

@Test func telemetryFullLine()        // sample state → exact string above
@Test func telemetryUnavailableLimit()  // codex unavailable → "CODEX 5H N/D"
@Test func telemetryWithoutAnthropicTime()

@Test func appearanceDefaults()       // solid, 0.80, blurred, live
@Test func opacityIsClamped()         // 0.1 → 0.30, 1.5 → 1.00
```

- [ ] **Step 2:** Run `swift test --filter "HUDPhaseTests|AnimationPolicyTests|TelemetryLineTests|AppearanceSettingsTests"`. Expected: build FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the same filter, then `swift test`. Expected: all green.
- [ ] **Step 5:** Commit: `feat(core): HUD timing, phase, animation policy, telemetry line, appearance model`.

---

### Task 2: App foundation — Theme, HUD primitives, clock, background, ticker

**Files:**
- Modify `Sources/EdgeDashboard/Constants/Theme.swift`. Replace the palette with the HUD palette, add the font helpers (`Font.hudDisplay(size:scale:)` for DIN Alternate Bold and `Font.hudMono(size:scale:)` for SF Mono), and add sizes for panels, brackets, glow radii and ring geometry. Keep the existing size names used by layouts where they still apply.
- Create `Sources/EdgeDashboard/Views/HUD/GlassPanel.swift`: a `ViewModifier` `.glassPanel(tint:scale:)` that draws the border, the gradient fill, an inner glow and the two corner brackets. The tint defaults to cyan; waiting rows pass `Theme.Palette.waiting`.
- Create `Sources/EdgeDashboard/Views/HUD/HUDBackground.swift`: radial background, grid offset by `phase.gridOffsetFraction`, scan band at `phase.scanFraction`, static scanlines. Use `Canvas` for the grid and scanlines.
- Create `Sources/EdgeDashboard/Views/HUD/TelemetryTicker.swift`: one line of mono text scrolling by `phase.tickerFraction` and clipped. It is shown only in the wide and medium layouts.
- Create `Sources/EdgeDashboard/Views/HUD/HUDClock.swift`:
  - an `EnvironmentValues.hudPhase` key, defaulting to `.still`;
  - `HUDClockView<Content>`, which wraps its content in `TimelineView(.animation(minimumInterval: 1 / HUDTiming.framesPerSecond, paused: !isAnimating))` and sets the phase from `context.date` relative to a start date.
- Modify `Sources/EdgeDashboard/Views/SectionLabel.swift`: luminous dash, then mono text with tracking. It takes an optional "hot" segment for the waiting count.
- Modify `Sources/EdgeDashboard/Views/DashboardView.swift` and `DashboardScreen.swift`. The root is `HUDBackground` with the layout on top, and the ticker sits at the bottom when the layout is not narrow. `DashboardScreen` provides the clock (`HUDClockView`) and the `isAnimating` input.
- Create `Sources/EdgeDashboard/Services/AnimationGate.swift`:
  - `@MainActor @Observable`;
  - observes window occlusion (`NSWindow.didChangeOcclusionStateNotification`), `NSWorkspace` `screensDidSleep` / `screensDidWake`, and `accessibilityDisplayOptionsDidChangeNotification`;
  - exposes `isAnimating` through `AnimationPolicy`, with the style taken from the settings. Task 4 supplies the style; until then use `.live`.
- Modify `Sources/EdgeDashboard/Services/PreviewRenderer.swift` so it renders with `.environment(\.hudPhase, .still)` and no clock.
- Modify `Sources/EdgeDashboard/Services/AppController.swift` to own the `AnimationGate` and hand it to the screen and the window.

**Interfaces:**
- Consumes everything from Task 1.
- Produces:
  - `Theme` (new palette and fonts);
  - `.glassPanel(tint:scale:)`;
  - `SectionLabel(title:hot:rest:scale:)` (or the equivalent you settle on, documented in the report);
  - `@Environment(\.hudPhase)`;
  - `AnimationGate`.

- [ ] **Step 1:** Implement. The columns keep their current internals in this task; they only pick up the new palette, fonts and the panel modifier where it is trivial.
- [ ] **Step 2:** `swift build` with no warnings, and `swift test` green.
- [ ] **Step 3:** Run `.build/debug/EdgeDashboard --render-preview <scratch>` and attach the 2560×720 PNG path to the report. Background, labels and ticker must be visible.
- [ ] **Step 4:** Commit: `feat(app): HUD theme, glass panels, animated background and telemetry ticker`.

---

### Task 3: Columns — rings, session rows, chart; screenshots

**Files:**
- Modify `Sources/EdgeDashboard/Views/LimitsColumn.swift`. Restyle into HUD gauges and split them into a new `Views/HUD/HUDRing.swift`:
  - a progress arc with glow;
  - a ring of 60 ticks, every fifth one long, rotated by `phase.tickRotationDegrees`;
  - 6 inner arc segments rotated by `phase.segmentRotationDegrees`;
  - the value in the center with "5H" below;
  - the name in DIN, uppercase and tracked;
  - "RESET TRA …" in mono;
  - the weekly segmented bar, made of 8-pt segments with 3-pt gaps (base values), filled in the provider color with glow.
  - The existing `LimitDisplay` cases keep their texts: "~", "n/d" plus recent tokens, and "reset avvenuto".
- Modify `Sources/EdgeDashboard/Views/SessionRow.swift` and `SessionsColumn.swift`:
  - rows use `.glassPanel` and a diamond indicator;
  - waiting rows get the warm tint and a glow whose radius and opacity follow `phase.pulse`;
  - working rows get a cyan diamond with glow;
  - idle rows are drawn at 50% opacity;
  - the provider tag is an outlined mono tag in the provider color;
  - the action and the time are in mono;
  - the header uses `SectionLabel` with the hot waiting count.
- Modify `Sources/EdgeDashboard/Views/StatsColumn.swift`:
  - bars with vertical gradients and glow, Claude at the bottom and Codex on top;
  - today's bar lighter, with "OGGI" below it;
  - faint horizontal guide lines;
  - in the wide and medium layouts only, a sweep line at `phase.sweepFraction`;
  - "OGGI 4,1M TOP" in mono and DIN, and the top projects with mono percentages;
  - the legend rendered as diamonds.
- Modify `Sources/EdgeDashboard/Views/PreviewData.swift` only if needed.
- Regenerate `docs/screenshots/*.png` with `--render-preview`. Also save one extra PNG with the phase at the pulse peak (`HUDPhase(elapsed: 0.9)`) as `docs/screenshots/dashboard-2560x720-pulse.png`, through a preview-only option or a second phase in the preview list.

**Interfaces:**
- Consumes Task 2's primitives and `@Environment(\.hudPhase)`.
- Produces the restyled columns and the screenshots.

- [ ] **Step 1:** Implement the ring, the rows and the chart.
- [ ] **Step 2:** `swift build` (no warnings) and `swift test`.
- [ ] **Step 3:** Regenerate the screenshots. Compare the 2560×720 PNG against mockup B: open `docs/mockups/hud-style-options.html` and note the differences in the report. Check that 600×900 and the minimum size have no clipping, with the ticker and sweep hidden in narrow.
- [ ] **Step 4:** Commit: `feat(app): HUD rings, session rows and chart; refresh screenshots`.

---

### Task 4: Appearance settings window and translucent dashboard window

**Files:**
- Create `Sources/EdgeDashboard/Services/AppearanceStore.swift`: `@MainActor @Observable`. It loads `AppearanceSettings` from UserDefaults through keys in `ShellSettings` (`appearanceBackground`, `appearanceOpacity`, `appearanceBlur`, `appearanceAnimation`) and writes back on change.
- Create `Sources/EdgeDashboard/Views/SettingsView.swift`, a SwiftUI `Form`:
  - "Sfondo": a segmented `Picker` with "Pieno" and "Semitrasparente";
  - "Opacità": a `Slider` from 30 to 100% showing the value, disabled when the background is solid;
  - "Sfocatura": a `Toggle`, disabled when the background is solid;
  - "Animazioni": a segmented `Picker` with "Vive" and "Statiche".
  - All strings go in Copy.
- Modify `EdgeDashboardApp.swift`: add a `Settings { SettingsView(store:) }` scene. Add the menu item "Impostazioni…" in `MenuBarContent`. It uses `SettingsLink`, or `NSApp.sendAction(Selector(("showSettingsWindow:")))` with `NSApp.activate()` if `SettingsLink` misbehaves in a `MenuBarExtra`, and the keyboard shortcut ⌘,.
- Modify `Sources/EdgeDashboard/Services/EdgeWindowController.swift`. Add `applyAppearance(_ settings: AppearanceSettings)`:
  - **Solid:** `isOpaque = true`, background `Theme` background, no effect view.
  - **Translucent:** `isOpaque = false`, `backgroundColor = .clear`. The content view becomes a container with an `NSVisualEffectView` (`blendingMode = .behindWindow`, `material = .hudWindow`, `state = .active`) when blurred, and the `NSHostingView` on top. The HUD background fill uses `settings.opacity`.
  - `placeOnEdge` and `placeAsWindow` must not reset these properties.
- Full screen in window mode (Mauro's request, see the spec's "Dashboard a tutto schermo"):
  - set the window-mode `collectionBehavior` to `.fullScreenPrimary` (constant in `ShellSettings`), so the green button works;
  - add a "Tutto schermo" item (⌃⌘F) in `MenuBarContent` that calls `toggleFullScreen` on the dashboard window, available only in window mode;
  - switching to Edge mode while full screen first exits full screen, waiting for `didExitFullScreenNotification`, then places the window on the Edge;
  - the appearance (translucency, blur) survives entering and exiting full screen.
- `DashboardView` and `HUDBackground` read the opacity, through the environment or a parameter, and draw their base fill at that opacity. The grid, scan and content stay at full strength.
- `AnimationGate` takes the style from `AppearanceStore`.

**Interfaces:**
- Consumes `AppearanceSettings` (Task 1), `AnimationGate` and `HUDBackground` (Task 2).
- Produces the settings window and the translucent window.

- [ ] **Step 1:** Implement.
- [ ] **Step 2:** `swift build` (no warnings) and `swift test`.
- [ ] **Step 3:** Manual check with `.build/debug/EdgeDashboard` and a scratch `EDGE_DASHBOARD_DATA_DIR`. The debug binary's defaults domain is `EdgeDashboard`, never `com.maurosala.edge-dashboard`.
  - Write `appearanceBackground=translucent`, `appearanceOpacity=0.3` and `appearanceBlur=1` into that domain.
  - Launch, take a window screenshot with `screencapture -l <windowid>`, kill the PID, and confirm the desktop shows through.
  - Repeat with `appearanceAnimation=still`, then sample CPU with `ps -o %cpu` over 10 s: it should be about 0.
  - Delete the keys afterwards.
- [ ] **Step 4:** Update the README with a short "Aspetto" section covering the settings window and its options.
- [ ] **Step 5:** Commit: `feat(app): appearance settings and translucent window`.
