import SwiftUI

/// Base sizes of the HUD, for the 2560×720 Edge strip at scale 1; views multiply them by `LayoutMetrics.scale`.
/// Glow radii are SwiftUI shadow/blur radii, about half the mockup's CSS blur values.
extension Theme {
    enum Size {
        static let padding: CGFloat = 36
        static let columnGap: CGFloat = 30
        static let labelGap: CGFloat = 16
        static let textLineGap: CGFloat = 6
        static let legendGap: CGFloat = 8

        // Section label: luminous dash, then mono text.

        // Ticker bar along the bottom, edge to edge: event ticker, status note (import / failed ingestion) and the
        // sync indicator. The mockup's footer: 11 px text and 4 px padding, × 1.3.
        static let tickerBarHeight: CGFloat = 31.2
        /// Between the zones and the ticker bar.
        static let footerGap: CGFloat = 10.4
        /// The ticker line's own height inside the bar.
        static let tickerHeight: CGFloat = 22
        /// Copies of the ticker line laid end to end in the `--render-preview` snapshots, enough for the widest
        /// one. The live ticker renders one copy and repeats it as needed (`StripTiling`).
        static let tickerSnapshotCopies = 8
    }

    /// Glass panels (`.glassPanel`): border, gradient fill, glow, corner brackets.
    enum Glass {
        static let borderWidth: CGFloat = 1
        static let glowWidth: CGFloat = 14
        static let glowBlur: CGFloat = 12
        static let bracketLength: CGFloat = 16
        static let bracketLineWidth: CGFloat = 2
        static let bracketGlow: CGFloat = 3

        // Cool panel (every panel but waiting rows)
        static let coolBorderOpacity = 0.35
        static let coolFillStartOpacity = 0.08
        static let coolFillEndOpacity = 0.02
        static let coolGlowOpacity = 0.06

        // Hot panel (waiting): full border, warmer fill and stronger glow.
        static let hotBorderOpacity = 1.0
        static let hotFillStartOpacity = 0.22
        static let hotFillEndOpacity = 0.04
        static let hotGlowOpacity = 0.2

        // Ready panel ("Answer ready"): green, between cool and hot, no pulse.
        static let readyBorderOpacity = 0.7
        static let readyFillStartOpacity = 0.14
        static let readyFillEndOpacity = 0.03
        static let readyGlowOpacity = 0.1

        // "Aumenta contrasto": full, thicker border.
        static let highContrastBorderOpacity = 1.0
        static let highContrastBorderWidth: CGFloat = 2
    }

    /// Limit ring geometry, in the mockup's 190-point ring box; `HUDRing` scales it to its `box`.
    enum Ring {
        static let box: CGFloat = 190
        /// Progress starts at 12 o'clock.
        static let startDegrees: Double = -90
        static let progressRadius: CGFloat = 78
        static let progressWidth: CGFloat = 10
        static let progressGlow: CGFloat = 4
        static let tickCount = 60
        /// Every n-th tick is long and brighter.
        static let longTickEvery = 5
        static let tickInnerRadius: CGFloat = 92
        static let shortTickLength: CGFloat = 6
        static let longTickLength: CGFloat = 12
        static let tickWidth: CGFloat = 1.5
        static let shortTickOpacity = 0.25
        static let longTickOpacity = 0.6
        static let segmentCount = 6
        static let segmentRadius: CGFloat = 64
        static let segmentWidth: CGFloat = 2
        /// Each segment starts this far into its sixth of the circle and spans `segmentSweepDegrees`.
        static let segmentStartDegrees: Double = 6
        static let segmentSweepDegrees: Double = 34
        static let segmentOpacity = 0.35
        static let valueGlow: CGFloat = 8
        /// A long value ("~100%") shrinks down to this to stay inside the inner segments.
        static let valueMinimumScale: CGFloat = 0.6
        /// Diameter including the long ticks, which reach past `box`: the ring's layout size, so nothing clips.
        static let extent: CGFloat = 2 * (tickInnerRadius + longTickLength)
    }
}
