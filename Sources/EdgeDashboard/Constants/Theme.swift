import SwiftUI
import DashboardCore

/// Colors, opacities and type of the holographic HUD (mockup "B · Vivo"). Sizes live in `ThemeGeometry.swift`;
/// they are for the 2560×720 Edge strip at scale 1 and views multiply them by `LayoutMetrics.scale`.
enum Theme {
    enum Palette {
        // Base colors
        static let background = Color(hex: 0x02070D)
        /// Radial glow rising from the bottom center of the background.
        static let backgroundGlow = Color(hex: 0x06283A)
        static let cyan = Color(hex: 0x2FD8FF)
        static let ice = Color(hex: 0x8FF3FF)
        static let violet = Color(hex: 0xA98BFF)
        /// Amber yellow, reserved for "waiting" (Mauro's choice, live test 2026-12-10: the old orange read as
        /// Claude's). The family keeps the relationships of the first palette (base 0xFF9A3C): per RGB channel,
        /// `hotPulse` is the base deepened (green × 0.91, blue × 0.67), `hotBracket` the base 53 % toward white,
        /// `hotText` 71 % toward white.
        static let hot = Color(hex: 0xFFC940)
        static let hotGlow = hotPulse.opacity(Opacity.hotGlow)
        /// Pulsing glow around a waiting row.
        static let hotPulse = Color(hex: 0xFFB72B)
        /// Corner brackets of a waiting panel.
        static let hotBracket = Color(hex: 0xFFE6A5)
        /// Action text of a waiting row.
        static let hotText = Color(hex: 0xFFEFC8)
        /// Project name of a waiting row.
        static let hotTitle = Color.white
        static let scanlineShade = Color.black

        // Text
        static let textPrimary = Color(hex: 0xDFF9FF)
        static let textMuted = Color(hex: 0xBEEBFF).opacity(Opacity.secondaryText)
        /// `textMuted` under "Aumenta contrasto".
        static let textMutedHighContrast = Color(hex: 0xBEEBFF).opacity(Opacity.secondaryTextHighContrast)
        /// Section labels and the counts beside them.
        static let label = cyan
        static let labelGlow = cyan.opacity(Opacity.labelGlow)
        static let ticker = cyan.opacity(Opacity.ticker)

        // HUD pieces
        static let gridLine = cyan.opacity(Opacity.gridLine)
        static let bracket = ice
        static let scanBand = cyan.opacity(Opacity.scanBand)
        /// Empty segments of the weekly bar.
        static let weekTrack = cyan.opacity(Opacity.weekTrack)
        /// Horizontal guides of the token chart: the background grid's line color, so they read as part of it.
        static let chartGuide = gridLine
        static let chartBaseline = cyan.opacity(Opacity.chartBaseline)
        /// Top of today's Claude bar.
        static let todayBarTop = Color.white

        // Meaning
        /// Provider colours (Mauro's choice): Claude's brand orange, Codex violet, Antigravity Google blue.
        static let claude = Color(hex: 0xD97757)
        static let codex = violet
        static let antigravity = Color(hex: 0x6EA8FF)
        /// Opaque panel surface under "Riduci trasparenza" (design token "Superficie pannelli").
        static let panelSolid = Color(hex: 0x0B1726)
        /// The top bar's discreet degraded-data note: cool, never warm (amber is for "waiting", coral for errors).
        static let staleNote = ice
        static let working = cyan
        static let waiting = hot
        /// "Answer ready": green and static, not a request (design token "conclusa").
        static let ready = Color(hex: 0x6DE3B1)
        /// A confirmed error: coral, never pulsing; pinker and brighter than Claude's orange.
        static let error = Color(hex: 0xFF6D7A)
        /// "Not updated": cool, like the degraded-data note.
        static let unknownState = ice
        /// Outline around the pinned session row.
        static let selection = Color.white
        /// Outline of the idle diamond; idle rows are drawn at `Opacity.idleRow` as a whole.
        static let idle = textMuted

        /// Secondary text: brighter under "Aumenta contrasto".
        static func secondaryText(highContrast: Bool) -> Color {
            highContrast ? textMutedHighContrast : textMuted
        }

        static func provider(_ provider: Provider) -> Color {
            switch provider {
            case .claude: claude
            case .codex: codex
            case .antigravity: antigravity
            }
        }
    }

    /// Opacities of the mockup's rgba() colors and layers.
    enum Opacity {
        static let secondaryText = 0.55
        static let secondaryTextHighContrast = 0.9
        static let labelGlow = 0.35
        static let hotGlow = 0.55
        static let ticker = 0.45
        static let gridLine = 0.10
        /// The grid layer as a whole, on top of the line color.
        static let gridLayer = 0.45
        static let scanBand = 0.07
        static let scanlineShade = 0.55
        /// The scanlines layer as a whole.
        static let scanlines = 0.18
        /// Unfilled part of a ring, on top of the provider color.
        static let track = 0.14
        static let idleRow = 0.5
        /// A secondary line of the Activity Stream (a tool change while working): dimmed under the state changes.
        static let secondary = 0.5
        /// The same line under "Aumenta contrasto": still under the state changes, easier to read.
        static let secondaryHighContrast = 0.8
        static let tag = 0.85
        static let weekTrack = 0.18
        static let chartBaseline = 0.35
        static let barGlow = 0.35
        /// Bar gradients, bottom to top.
        static let claudeBarBottom = 0.25
        static let claudeBarTop = 0.85
        static let codexBarBottom = 0.35
        static let codexBarTop = 0.9
        static let todayBarBottom = 0.5
    }

    enum Weight {
        /// Coloured labels that carry a state (ERRORS, AUTO · SUPERVISING) under "Aumenta contrasto": same colour,
        /// heavier strokes.
        static let highContrastLabel: Font.Weight = .semibold
    }

    enum FontName {
        /// DIN Alternate ships only in Bold on macOS.
        static let display = "DINAlternate-Bold"
    }

    enum FontSize {
        static let label: CGFloat = 15
        static let ticker: CGFloat = 13
        // Limit gauges
        /// Percentage in a regular ring; a compact ring shrinks it with the ring.
        static let ringValue: CGFloat = 54
        static let ringUnit: CGFloat = 13
        // Top bar
        static let macName: CGFloat = 24
        static let topBarCount: CGFloat = 16
        static let staleNote: CGFloat = 14
        static let hudButton: CGFloat = 14
        // Quota cards
        static let quotaName: CGFloat = 24
        static let quotaTag: CGFloat = 11
        static let remainingLabel: CGFloat = 14
        static let quotaMeta: CGFloat = 15
        static let quotaAwaiting: CGFloat = 19
        static let quotaSecondary: CGFloat = 15
        static let quotaSetup: CGFloat = 16
        // Session rows
        static let project: CGFloat = 27
        static let action: CGFloat = 19
        static let time: CGFloat = 20
        // Statistics
        static let legend: CGFloat = 14
        static let chartDay: CGFloat = 12
        static let todayLabel: CGFloat = 15
        static let todayValue: CGFloat = 48
        static let topProject: CGFloat = 21
    }

    /// Letter spacing of uppercase mono text, as a fraction of its size (em).
    enum Tracking {
        static let label: CGFloat = 0.32
        static let ticker: CGFloat = 0.3
        static let ringValue: CGFloat = 0.02
        static let ringUnit: CGFloat = 0.3
        static let macName: CGFloat = 0.14
        static let topBarCount: CGFloat = 0.2
        static let staleNote: CGFloat = 0.16
        static let hudButton: CGFloat = 0.22
        static let quotaName: CGFloat = 0.12
        static let quotaTag: CGFloat = 0.2
        static let remainingLabel: CGFloat = 0.24
        /// The remaining percentage of a quota card (its size: `QuotaCardStyle.remainingValue`).
        static let remainingValue: CGFloat = 0.02
        static let quotaMeta: CGFloat = 0.06
        static let quotaSecondary: CGFloat = 0.08
        static let quotaSetup: CGFloat = 0.04
        static let project: CGFloat = 0.06
        static let action: CGFloat = 0.04
        static let time: CGFloat = 0.06
        static let legend: CGFloat = 0.25
        static let chartDay: CGFloat = 0.25
        static let todayLabel: CGFloat = 0.2
        static let todayValue: CGFloat = 0.04
        static let topProject: CGFloat = 0.05
    }

    /// Column proportions of the layouts (fractions of the content width or height).
    enum Proportion {
        /// Widest the status note may grow (fraction of the window width) before truncating.
        static let statusNoteMaxWidth: CGFloat = 0.5
    }

    enum Symbol {
        static let warning = "exclamationmark.triangle"
        static let settings = "gearshape"
        static let statistics = "chart.bar"
        /// ⇄ at a quota card's top right: tapping it swaps the windows.
        static let swapWindow = "arrow.left.arrow.right"
        static let openInApp = "arrow.up.forward.app"
        /// "‹ Sessions" (single-column detail) and ✕ (the detail panel over the sessions).
        static let back = "chevron.left"
        static let close = "xmark"
        /// "◉": the row AUTO shows.
        static let followed = "smallcircle.filled.circle"

        static func windowMode(_ mode: WindowMode) -> String {
            switch mode {
            case .edge: "rectangle.split.3x1"
            case .window: "macwindow"
            case .floating: "square.on.square"
            }
        }
    }

    /// Letter spacing in points for `em` at a base font size and layout scale.
    static func tracking(_ em: CGFloat, size: CGFloat, scale: CGFloat) -> CGFloat {
        em * size * scale
    }
}

extension Font {
    /// DIN Alternate Bold, for names and large numbers.
    static func hudDisplay(size: CGFloat, scale: CGFloat) -> Font {
        .custom(Theme.FontName.display, fixedSize: size * scale)
    }

    /// SF Mono, for labels, tags, metadata and times (uppercase, tracked: see `Theme.Tracking`).
    static func hudMono(size: CGFloat, scale: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * scale, weight: weight, design: .monospaced)
    }
}

extension Color {
    private static let channelMax: Double = 255
    private static let byteMask = 0xFF
    private static let redShift = 16
    private static let greenShift = 8

    /// Opaque sRGB color from 0xRRGGBB.
    init(hex: Int) {
        self.init(
            .sRGB,
            red: Double((hex >> Self.redShift) & Self.byteMask) / Self.channelMax,
            green: Double((hex >> Self.greenShift) & Self.byteMask) / Self.channelMax,
            blue: Double(hex & Self.byteMask) / Self.channelMax
        )
    }
}
