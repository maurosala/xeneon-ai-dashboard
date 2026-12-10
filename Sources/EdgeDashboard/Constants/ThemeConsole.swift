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
        /// The amber outline of NEEDS YOU while a request is unseen: just outside the count, layout unchanged.
        static let alertOutlineInset: CGFloat = 6
        static let alertOutlineWidth: CGFloat = 1.5
        static let alertGlow: CGFloat = 8
    }

    enum HUDButton {
        static let paddingH: CGFloat = 16
        static let paddingV: CGFloat = 8
        /// `.hudCompact`: as tall as a section label.
        static let compactPaddingV: CGFloat = 1
        static let iconGap: CGFloat = 8
        static let fillOpacity = 0.08
        static let pressedFillOpacity = 0.24
        /// A button showing the current mode (STATISTICS while the statistics are shown).
        static let activeFillOpacity = 0.2
        static let activeGlow: CGFloat = 8
        /// An alerting button (SHOW MOST URGENT while a request is unseen): amber border, text and glow.
        static let alertGlow: CGFloat = 8
        static let borderOpacity = 0.5
        static let borderWidth: CGFloat = 1
    }

    /// One card per visible provider: small ring, remaining percentage, secondary window row, group rows.
    enum Quota {
        /// Medium and narrow layouts.
        static let regular = QuotaCardStyle(
            ringBox: 76, ringGap: 18, remainingValue: 64, valueGlow: 8, rowGap: 8, paddingV: 12, cardSpacing: 14,
            placesResetBesideValue: false
        )
        /// The wide layout (the Edge, 720 pt high at scale 1; spec: "le tre schede quota sono compatte: una ciambella
        /// piccola più una riga per finestra"): three cards with readings, Antigravity with its group rows, fit the
        /// quota zone without scrolling.
        static let compact = QuotaCardStyle(
            ringBox: 50, ringGap: 14, remainingValue: 40, valueGlow: 6, rowGap: 5, paddingV: 9, cardSpacing: 10,
            placesResetBesideValue: true
        )
        static let paddingH: CGFloat = 18
        static let headerGap: CGFloat = 12
        /// "REMAINING" label ↔ the value.
        static let readoutGap: CGFloat = 10
        static let secondaryBarWidth: CGFloat = 120
        static let secondaryItemGap: CGFloat = 12
        /// The name's line ↔ the tags dropped under it.
        static let headerLineGap: CGFloat = 2
        /// ⇄'s tap area reaches this far past the symbol on every side (the Edge is a touch screen), layout unchanged.
        static let swapTouchInset: CGFloat = 12
        static let tagPaddingH: CGFloat = 8
        static let tagPaddingV: CGFloat = 3
        static let tagBorder: CGFloat = 1
        static let tagBorderOpacity = 0.6
        /// "AWAITING UPDATE" wraps onto a second line before it shrinks, and never below this.
        static let awaitingMinimumScale: CGFloat = 0.85
        static let awaitingLineLimit = 2
        /// Model groups listed under the secondary row (Antigravity), at most this many. On the Edge the compact
        /// Antigravity card with three group rows still fits beside two other compact cards with readings.
        static let maxGroupRows = 3
        static let groupRowGap: CGFloat = 4
        static let groupBarWidth: CGFloat = 90
        /// Narrowest value column of a group row ("100%"), so the bars of the rows line up.
        static let groupValueMinWidth: CGFloat = 52
        /// A group name truncates down to this width, never less, even beside "awaiting update".
        static let groupNameMinWidth: CGFloat = 120
    }
}

/// The request text in the detail (`RequestTextFacts`): questions with their options, a plan, a permission's command.
extension Theme.Detail {
    /// A proposed plan shows at most this many lines; the rest is cut at the tail.
    static let planLines = 10
    /// A permission's command or request shows at most this many lines.
    static let commandLines = 4
    /// Between two questions of one request.
    static let questionGap: CGFloat = 16
    /// An option line ("· Italiano") is indented this much under its label.
    static let optionIndent: CGFloat = 14
    /// Between two option lines.
    static let optionGap: CGFloat = 2
}
