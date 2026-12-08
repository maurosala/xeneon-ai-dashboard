import SwiftUI

/// Base sizes of the HUD, for the 2560×720 Edge strip at scale 1; views multiply them by `LayoutMetrics.scale`.
/// Glow radii are SwiftUI shadow/blur radii, about half the mockup's CSS blur values.
extension Theme {
    enum Size {
        static let padding: CGFloat = 36
        static let columnGap: CGFloat = 30
        static let sectionGap: CGFloat = 30
        static let labelGap: CGFloat = 16
        static let textLineGap: CGFloat = 6
        static let rowHeight: CGFloat = 64
        static let rowSpacing: CGFloat = 12
        static let rowPadding: CGFloat = 22
        static let rowItemGap: CGFloat = 20
        /// Longest a project name may grow before truncating, so the action text keeps room.
        static let projectMaxWidth: CGFloat = 520
        /// Room always left to the action text (enough for a few letters and the ellipsis).
        static let detailMinWidth: CGFloat = 80
        static let overflowHeight: CGFloat = 26
        static let legendGap: CGFloat = 8
        /// Statistics block height in the single-column layout.
        static let narrowStatsHeight: CGFloat = 340

        // Section label: luminous dash, then mono text.
        static let labelDashWidth: CGFloat = 26
        static let labelDashHeight: CGFloat = 2
        static let labelDashGap: CGFloat = 14
        static let labelDashGlow: CGFloat = 4
        static let labelTextGlow: CGFloat = 5
        static let labelHotGlow: CGFloat = 6

        // Bottom strip, inside the bottom padding: telemetry ticker and status note (import / stale data).
        static let tickerHeight: CGFloat = 20
        /// Copies of the telemetry line laid end to end: enough to cover the widest wide-layout window at the
        /// smallest scale.
        static let tickerCopies = 8
        static let footerInset: CGFloat = 10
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

        // "Aumenta contrasto": full, thicker border.
        static let highContrastBorderOpacity = 1.0
        static let highContrastBorderWidth: CGFloat = 2
    }

    /// Background layers (`HUDBackground`). Radial gradients follow CSS `radial-gradient(ellipse at …)` with the
    /// default farthest-corner size; stops are fractions of that ellipse.
    enum Backdrop {
        static let glowCenter = UnitPoint(x: 0.5, y: 1.2)
        /// Where the glow has faded into the background color.
        static let glowEndStop = 0.6
        static let gridMaskCenter = UnitPoint(x: 0.5, y: 0.6)
        /// Grid fully visible inside this stop, gone past `gridMaskEndStop`.
        static let gridMaskStartStop = 0.3
        static let gridMaskEndStop = 0.8
        static let gridLineWidth: CGFloat = 1
        static let scanBandHeight: CGFloat = 140
        /// Scanlines: one dark line of `scanlineThickness` every `scanlinePeriod` points (not scaled: a screen texture).
        static let scanlinePeriod: CGFloat = 3
        static let scanlineThickness: CGFloat = 1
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
