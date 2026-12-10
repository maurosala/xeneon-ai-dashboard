import SwiftUI

/// Base sizes of the console components (`Views/Components`), for the 2560×720 strip at scale 1: the Stitch mockup's
/// CSS px × 1.3. Views multiply them by `LayoutMetrics.scale`.
extension Theme {
    enum Component {
        // Console card
        static let cardRadius: CGFloat = 15.6
        static let cardBorderWidth: CGFloat = 1
        /// The followed card's glow: radius (16 × 1.3) and opacity.
        static let followedGlowRadius: CGFloat = 20.8
        static let followedGlowOpacity = 0.22
        /// A state-toned card's border, as a share of the state colour.
        static let stateBorderOpacity = 0.5
        /// "Aumenta contrasto": the border and the surface get denser.
        static let highContrastBorderOpacity = 0.8
        static let highContrastSurfaceOpacity = 0.85

        // Status pill
        static let pillFont: CGFloat = 14.3
        static let pillTracking: CGFloat = 0.1
        static let pillPaddingH: CGFloat = 13
        static let pillPaddingV: CGFloat = 3.9
        static let pillGap: CGFloat = 7.8
        static let pillFillOpacity = 0.1
        static let pillBorderOpacity = 0.4
        static let prominentFillOpacity = 0.15
        static let prominentGlow: CGFloat = 10.4
        static let prominentGlowOpacity = 0.45

        // Provider tag
        static let tagFont: CGFloat = 14.3
        static let tagTracking: CGFloat = 0.1
        static let tagRadius: CGFloat = 5.2
        static let tagPaddingH: CGFloat = 10.4
        static let tagPaddingV: CGFloat = 3.9
        static let tagFillOpacity = 0.15
        static let tagBorderOpacity = 0.4

        // Status dot
        static let dotDiameter: CGFloat = 11.7
        static let dotGlow: CGFloat = 10.4
        static let dotGlowOpacity = 0.8

        // Field box
        static let fieldFont: CGFloat = 17
        static let fieldRadius: CGFloat = 10.4
        static let fieldPaddingH: CGFloat = 10.4
        static let fieldPaddingV: CGFloat = 7.8
        static let fieldFillOpacity = 0.75
        /// A tinted field's border (a request's tool and command in amber), as a share of the tint.
        static let fieldTintBorderOpacity = 0.35

        // Top bar and ticker bar
        static let topBarOpacity = 0.85
        static let tickerBarOpacity = 0.9
        /// The hairline between a bar and the zones.
        static let barDividerOpacity = 0.5

        // Sparkline
        static let sparklineLineWidth: CGFloat = 2
        static let sparklineBaselineOpacity = 0.35
        /// Top of the value scale when no sample goes above it.
        static let sparklineMinimumMax = 1.0

        // Grid background
        static let gridStep: CGFloat = 36.4
        static let gridLineWidth: CGFloat = 1

        // Section label
        static let sectionDashWidth: CGFloat = 20.8
        static let sectionDashHeight: CGFloat = 1
        static let sectionGap: CGFloat = 13
        static let sectionFont: CGFloat = 14.3
        static let sectionTracking: CGFloat = 0.12
        static let sectionTrailingGap: CGFloat = 16
    }
}

extension Theme.Palette {
    /// Card surfaces without their opacity, so "Aumenta contrasto" can choose its own.
    static let cardSurfaceBase = Color(hex: 0x1A2122)
    static let cardFollowedBase = Color(hex: 0x242B2D)
    static let borderBase = Color(hex: 0x3C494C)
    /// Technical field boxes and the bars: darker than the background.
    static let fieldBox = Color(hex: 0x090F11)
}
