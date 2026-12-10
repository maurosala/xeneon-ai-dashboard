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

    /// Soft glow along a waiting card's border, breathing from `restOpacity` (`pulse` 0) to `peakOpacity` (`pulse` 1).
    enum Pulse {
        static let outerWidth: CGFloat = 5
        static let outerRadius: CGFloat = 7
        static let outerOpacity = 0.4
        /// The mockup's rest opacities are about 45% of the peak ones (0.22 of 0.5, 0.10 of 0.22).
        static let restOpacity = 0.45
        static let peakOpacity = 1.0
        /// The one-shot glow of a request row that just arrived, over its pulse: as strong again as the peak.
        static let arrivalPeakOpacity = 1.0
        /// How far the glow spills past the row: half the outer stroke plus three blur radii (where a Gaussian blur
        /// has faded out). The pulse layer reaches this far, so its snapshot does not cut the glow.
        static let bleed: CGFloat = outerWidth / 2 + 3 * outerRadius
    }

    /// Token chart and the text under it (the mockup's statistics card, CSS px × 1.3).
    enum Chart {
        static let barGap: CGFloat = 10.4
        /// Height of the tallest day as a share of the plot.
        static let maxBarFraction: CGFloat = 0.93
        static let codexGap: CGFloat = 2.6
        static let barRadius: CGFloat = 2
        /// Bar gradients, top to bottom, as shares of the provider colour.
        static let barTopOpacity = 1.0
        static let barBottomOpacity = 0.25
        static let todayOutlineWidth: CGFloat = 1
        static let guideSpacing: CGFloat = 52
        static let lineWidth: CGFloat = 1
        /// The dark box around the plot and the day labels.
        static let boxPadding: CGFloat = 10.4
        static let boxRadius: CGFloat = 10.4
        static let boxFillOpacity = 0.65
        static let boxBorderOpacity = 0.35
        /// Plot ↔ "-13D … TODAY".
        static let dayLabelGap: CGFloat = 5.2
        static let dayFont: CGFloat = 14.3
        static let dayTracking: CGFloat = 0.02
        /// "4.1M": Space Grotesk Bold in the working colour.
        static let todayValueFont: CGFloat = 39
        static let todayValueTracking: CGFloat = -0.01
        static let todayGap: CGFloat = 10.4
        /// Between the TODAY line and the project rows.
        static let projectGap: CGFloat = 10.4
        static let projectFont: CGFloat = 14.3
        static let projectTracking: CGFloat = 0.02
        /// Name and share ↔ the bar under them.
        static let projectBarGap: CGFloat = 5.2
        static let projectBarHeight: CGFloat = 4
        static let legendFont: CGFloat = 14.3
        static let legendTracking: CGFloat = 0.02
        static let legendDotGap: CGFloat = 5.2
        static let legendItemGap: CGFloat = 10.4
    }
}
