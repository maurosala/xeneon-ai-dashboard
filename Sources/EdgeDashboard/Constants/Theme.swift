import SwiftUI
import DashboardCore

/// Colors, base sizes and type scale. Sizes are for the 2560×720 Edge strip at scale 1;
/// views multiply them by `LayoutMetrics.scale`.
enum Theme {
    enum Palette {
        static let background = Color(hex: 0x0B0D10)
        static let surface = Color(hex: 0x13171C)
        static let track = Color(hex: 0x1D2229)
        static let textPrimary = Color(hex: 0xE6E8EB)
        static let textMuted = Color(hex: 0x8A919B)
        static let tagText = Color(hex: 0xAAB1BA)
        static let claude = Color(hex: 0xD97757)
        static let codex = Color(hex: 0x5FA8FF)
        static let waiting = Color(hex: 0xF0A93B)
        static let waitingSurface = Color(hex: 0x2A1D0C)
        static let working = Color(hex: 0x3ECF8E)
        static let idle = Color(hex: 0x4A515A)

        static func provider(_ provider: Provider) -> Color {
            switch provider {
            case .claude: claude
            case .codex: codex
            }
        }
    }

    enum Size {
        static let padding: CGFloat = 36
        static let columnGap: CGFloat = 30
        static let sectionGap: CGFloat = 30
        static let labelGap: CGFloat = 16
        static let ringDiameter: CGFloat = 130
        static let ringLineWidth: CGFloat = 14
        static let ringTextGap: CGFloat = 26
        static let textLineGap: CGFloat = 6
        static let weeklyBarWidth: CGFloat = 205
        static let weeklyBarHeight: CGFloat = 12
        static let rowHeight: CGFloat = 64
        static let rowSpacing: CGFloat = 12
        static let rowPadding: CGFloat = 22
        static let rowItemGap: CGFloat = 20
        /// Longest a project name may grow before truncating, so the action text keeps room.
        static let projectMaxWidth: CGFloat = 520
        /// Room always left to the action text (enough for a few letters and the ellipsis).
        static let detailMinWidth: CGFloat = 80
        static let cornerRadius: CGFloat = 13
        static let dot: CGFloat = 15
        static let waitingStroke: CGFloat = 3
        static let waitingGlow: CGFloat = 10
        static let tagPaddingH: CGFloat = 11
        static let tagPaddingV: CGFloat = 3
        static let tagCorner: CGFloat = 8
        static let overflowHeight: CGFloat = 26
        static let barCorner: CGFloat = 4
        static let legendDot: CGFloat = 12
        static let legendGap: CGFloat = 8
        /// Statistics block height in the single-column layout.
        static let narrowStatsHeight: CGFloat = 340
        /// Distance of the status note (import / stale data) from the window corner.
        static let statusNoteInset: CGFloat = 10
    }

    enum FontSize {
        static let label: CGFloat = 15
        static let body: CGFloat = 20
        static let title: CGFloat = 22
        static let tag: CGFloat = 15
        static let ringValue: CGFloat = 30
        static let todayValue: CGFloat = 30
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

    /// Letter spacing of the uppercase section labels, as a fraction of their size (0.08em).
    static let labelTrackingEm: CGFloat = 0.08
}

extension Font {
    /// System font at a base size multiplied by the layout scale.
    static func dashboard(_ size: CGFloat, scale: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size * scale, weight: weight)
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
