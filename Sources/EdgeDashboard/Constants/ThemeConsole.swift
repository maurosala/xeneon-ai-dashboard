import SwiftUI

/// Base sizes of the console top bar, HUD buttons and quota cards, for the 2560×720 strip at scale 1; views
/// multiply them by `LayoutMetrics.scale`.
extension Theme {
    enum TopBar {
        static let height: CGFloat = 50
        /// Between the bar and the zones below it.
        static let gap: CGFloat = 18
        static let itemGap: CGFloat = 32
        static let buttonGap: CGFloat = 12
        static let symbolGap: CGFloat = 8
        static let dividerHeight: CGFloat = 1
        static let dividerOpacity = 0.35
        static let nameGlow: CGFloat = 6
        static let countGlow: CGFloat = 5
    }

    enum HUDButton {
        static let paddingH: CGFloat = 16
        static let paddingV: CGFloat = 8
        /// `.hudCompact`: as tall as a section label.
        static let compactPaddingV: CGFloat = 1
        static let iconGap: CGFloat = 8
        static let fillOpacity = 0.08
        static let pressedFillOpacity = 0.24
        /// A button showing the current mode (STATISTICHE while the statistics are shown).
        static let activeFillOpacity = 0.2
        static let activeGlow: CGFloat = 8
        static let borderOpacity = 0.5
        static let borderWidth: CGFloat = 1
    }

    /// One compact card per visible provider: small ring, remaining percentage, secondary window row, source line.
    enum Quota {
        /// Ring box (the mockup's 190-point viewBox scaled down): decoration, smaller than the remaining value beside it.
        static let ringBox: CGFloat = 76
        static let cardSpacing: CGFloat = 14
        static let paddingH: CGFloat = 18
        static let paddingV: CGFloat = 12
        static let rowGap: CGFloat = 8
        static let ringGap: CGFloat = 18
        static let headerGap: CGFloat = 12
        /// "RESIDUO" label ↔ the value.
        static let readoutGap: CGFloat = 10
        static let valueGlow: CGFloat = 8
        static let secondaryBarWidth: CGFloat = 120
        static let secondaryItemGap: CGFloat = 12
        static let sourceLineGap: CGFloat = 2
        static let tagPaddingH: CGFloat = 8
        static let tagPaddingV: CGFloat = 3
        static let tagBorder: CGFloat = 1
        static let tagBorderOpacity = 0.6
        /// "IN ATTESA DI AGGIORNAMENTO" wraps onto a second line before it shrinks, and never below this.
        static let awaitingMinimumScale: CGFloat = 0.85
        static let awaitingLineLimit = 2
        /// Model groups listed under the secondary row (Antigravity), at most this many: the Edge card has room for
        /// three rows.
        static let maxGroupRows = 3
        static let groupRowGap: CGFloat = 4
        static let groupBarWidth: CGFloat = 90
        /// Narrowest value column of a group row ("100%"), so the bars of the rows line up.
        static let groupValueMinWidth: CGFloat = 52
    }
}
