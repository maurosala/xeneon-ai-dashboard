import SwiftUI

/// Base sizes inside the three columns (mockup "B · Vivo"), for the 2560×720 strip at scale 1. Glow radii are
/// SwiftUI shadow/blur radii, about half the mockup's CSS blur values.
extension Theme {
    /// Limit gauges: ring, name, reset time, segmented weekly bar.
    enum Gauge {
        /// The mockup's gauge.
        static let regular = GaugeMetrics(ringBox: Ring.box, ringTextGap: 30, weekBarWidth: 220)
        /// Smaller ring and bar: two gauges side by side in the narrow layout, or one in a thin limits column.
        static let compact = GaugeMetrics(ringBox: 120, ringTextGap: 18, weekBarWidth: 120)
        static let spacing: CGFloat = 34
        static let unitGap: CGFloat = 2
        static let nameGap: CGFloat = 8
        static let metaGap: CGFloat = 14
        static let weekItemGap: CGFloat = 14
        static let weekBarHeight: CGFloat = 10
        static let weekSegment: CGFloat = 8
        static let weekSegmentGap: CGFloat = 3
        static let weekGlow: CGFloat = 3
    }

    /// Session rows: status diamond, provider tag, waiting accents.
    enum Row {
        static let diamond: CGFloat = 12
        static let idleDiamondBorder: CGFloat = 2
        static let workingGlow: CGFloat = 6
        static let waitingGlow: CGFloat = 8
        static let timeGlow: CGFloat = 5
        static let tagPaddingH: CGFloat = 10
        static let tagPaddingV: CGFloat = 4
        static let tagBorder: CGFloat = 1
    }

    /// Glow of a waiting row (mockup `hotPulse`): fixed radii and colors at the mockup's peak, the whole glow
    /// breathing from `restOpacity` (`pulse` 0, the mockup's rest strength) to `peakOpacity` (`pulse` 1).
    enum Pulse {
        static let outerWidth: CGFloat = 14
        /// Between the mockup's rest (10) and peak (20).
        static let outerRadius: CGFloat = 15
        static let outerOpacity = 0.5
        /// Between the mockup's rest (11) and peak (17).
        static let innerRadius: CGFloat = 14
        static let innerOpacity = 0.22
        /// The mockup's rest opacities are about 45% of the peak ones (0.22 of 0.5, 0.10 of 0.22).
        static let restOpacity = 0.45
        static let peakOpacity = 1.0
    }

    /// Token chart and the text under it.
    enum Chart {
        static let barGap: CGFloat = 18
        static let sideInset: CGFloat = 6
        /// Height of the tallest day as a share of the plot (the mockup's 380 of 410 points).
        static let maxBarFraction: CGFloat = 0.93
        static let codexGap: CGFloat = 3
        static let barGlow: CGFloat = 5
        static let guideSpacing: CGFloat = 82
        static let lineWidth: CGFloat = 1
        static let dayLabelHeight: CGFloat = 26
        static let sweepWidth: CGFloat = 3
        static let sweepGlow: CGFloat = 11
        /// The glow is wider than the beam by this much on each side (the mockup's box-shadow spread).
        static let sweepHalo: CGFloat = 6
        static let todayValueGlow: CGFloat = 9
        static let todayGap: CGFloat = 18
        static let topRowGap: CGFloat = 6
        static let legendDiamond: CGFloat = 10
        static let legendDiamondGap: CGFloat = 10
        static let legendItemGap: CGFloat = 24
    }
}
