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
        /// The only warm color: reserved for "aspetta te".
        static let hot = Color(hex: 0xFF9A3C)
        static let hotGlow = Color(hex: 0xFF8C28).opacity(Opacity.hotGlow)
        /// Corner brackets of a waiting panel.
        static let hotBracket = Color(hex: 0xFFD2A0)
        static let scanlineShade = Color.black

        // Text
        static let textPrimary = Color(hex: 0xDFF9FF)
        static let textMuted = Color(hex: 0xBEEBFF).opacity(Opacity.secondaryText)
        /// Section labels and the counts beside them.
        static let label = cyan
        static let labelGlow = cyan.opacity(Opacity.labelGlow)
        static let ticker = cyan.opacity(Opacity.ticker)

        // HUD pieces
        static let gridLine = cyan.opacity(Opacity.gridLine)
        static let bracket = ice
        static let scanBand = cyan.opacity(Opacity.scanBand)

        // Meaning
        static let claude = ice
        static let codex = violet
        static let working = cyan
        static let waiting = hot
        /// Idle marker; Task 3 draws the whole idle row at `Opacity.idleRow`.
        static let idle = textMuted
        /// Unfilled part of rings and bars.
        static let track = cyan.opacity(Opacity.track)
        static let tagText = textMuted

        static func provider(_ provider: Provider) -> Color {
            switch provider {
            case .claude: claude
            case .codex: codex
            }
        }
    }

    /// Opacities of the mockup's rgba() colors and layers.
    enum Opacity {
        static let secondaryText = 0.55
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
        static let track = 0.14
        static let idleRow = 0.5
    }

    enum FontName {
        /// DIN Alternate ships only in Bold on macOS.
        static let display = "DINAlternate-Bold"
    }

    enum FontSize {
        static let label: CGFloat = 15
        static let body: CGFloat = 20
        static let title: CGFloat = 22
        static let tag: CGFloat = 15
        static let ringValue: CGFloat = 30
        static let todayValue: CGFloat = 30
        static let ticker: CGFloat = 13
    }

    /// Letter spacing of uppercase mono text, as a fraction of its size (em).
    enum Tracking {
        static let label: CGFloat = 0.32
        static let tag: CGFloat = 0.24
        static let ticker: CGFloat = 0.3
    }

    /// Column proportions of the layouts (fractions of the content width or height).
    enum Proportion {
        static let wideLimits: CGFloat = 0.24
        static let wideStats: CGFloat = 0.30
        static let mediumLeft: CGFloat = 0.42
        static let narrowWaitingMax: CGFloat = 0.3
        /// Largest share of a session row a project name may take.
        static let projectMaxOfRow: CGFloat = 0.45
        /// Widest the status note may grow (fraction of the window width) before truncating.
        static let statusNoteMaxWidth: CGFloat = 0.5
    }

    enum Symbol {
        static let warning = "exclamationmark.triangle"
    }

    /// Rings start filling from 12 o'clock.
    static let ringStartDegrees: Double = -90

    /// Letter spacing in points for `em` at a base font size and layout scale.
    static func tracking(_ em: CGFloat, size: CGFloat, scale: CGFloat) -> CGFloat {
        em * size * scale
    }
}

extension Font {
    /// System font at a base size multiplied by the layout scale.
    static func dashboard(_ size: CGFloat, scale: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * scale, weight: weight)
    }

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
