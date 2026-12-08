import SwiftUI

/// Base sizes inside the zones (mockup "B · Vivo"), for the 2560×720 strip at scale 1. Glow radii are
/// SwiftUI shadow/blur radii, about half the mockup's CSS blur values.
extension Theme {
    /// Pieces shared by the quota cards: the ring's unit gap and the segmented bar.
    enum Gauge {
        static let unitGap: CGFloat = 2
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
        /// The one-shot glow of a request row that just arrived, over its pulse: as strong again as the peak.
        static let arrivalPeakOpacity = 1.0
        /// How far the glow spills past the row: half the outer stroke plus three blur radii (where a Gaussian blur
        /// has faded out). The pulse layer reaches this far, so its snapshot does not cut the glow.
        static let bleed: CGFloat = outerWidth / 2 + 3 * outerRadius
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
        static let todayValueGlow: CGFloat = 9
        static let todayGap: CGFloat = 18
        static let topRowGap: CGFloat = 6
        static let legendDiamond: CGFloat = 10
        static let legendDiamondGap: CGFloat = 10
        static let legendItemGap: CGFloat = 24
    }
}
