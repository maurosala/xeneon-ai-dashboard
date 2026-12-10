import SwiftUI

/// Base sizes of the console layout, for the 2560×720 Edge strip at scale 1; views multiply them by `LayoutMetrics.scale`.
/// Glow radii are SwiftUI shadow/blur radii, about half the mockup's CSS blur values.
extension Theme {
    enum Size {
        static let padding: CGFloat = 36
        static let columnGap: CGFloat = 30
        static let labelGap: CGFloat = 16
        static let textLineGap: CGFloat = 6
        static let legendGap: CGFloat = 8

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
}
