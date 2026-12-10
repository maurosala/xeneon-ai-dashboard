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

/// The Activity Stream under the session list (design §3), base points at scale 1. The list has priority: the stream
/// takes the column's height the list leaves over (`ActivityRoom`), between `minimumHeight` and `maximumHeight`; with
/// less than `minimumHeight` left over it starts collapsed, its header right under the list.
extension Theme {
    enum Activity {
        /// Least leftover for the stream to open by default (1280×360 at scale 0.6 never has it).
        static let minimumHeight: CGFloat = 200
        /// Tallest the open stream grows: a taller column stays empty under it.
        static let maximumHeight: CGFloat = 300
        /// What a stream opened by hand always leaves the list: its header and about one row.
        static let listFloor: CGFloat = 110
        /// The least an open stream takes: its header and one row (its ideal height when measured).
        static let openMinimum: CGFloat = 66
        /// Between the session list and the stream's header.
        static let zoneGap: CGFloat = 16
        /// The stream header's disclosure mark after "RECENT ACTIVITY".
        static let disclosureGap: CGFloat = 12
        static let rowFont: CGFloat = 16
        static let rowTracking: CGFloat = 0.06
        static let titleFont: CGFloat = 19
        static let titleTracking: CGFloat = 0.04
        static let rowPaddingV: CGFloat = 4
        static let rowSpacing: CGFloat = 2
        static let itemGap: CGFloat = 16
        /// The time column fits "14:05", so the tags line up; "YESTERDAY 23:59" pushes its own row.
        static let timeMinWidth: CGFloat = 56
        /// The provider column fits the "ANTIGRAVITY" tag, so the titles line up.
        static let providerMinWidth: CGFloat = 120
        /// Longest a title may grow before truncating, as a share of the row.
        static let titleMaxShare: CGFloat = 0.32
    }
}

/// The request text in the detail (`RequestTextFacts`): questions with their options, a plan, a permission's command.
/// The richer detail (design §4): its RECENT ACTIVITY rows and the TECHNICAL disclosure.
extension Theme.Detail {
    /// Longest an overview activity row's title grows before truncating, so the phrase keeps room.
    static let activityTitleMaxWidth: CGFloat = 260
    /// A section label ("TECHNICAL", "RECENT ACTIVITY") ↔ its disclosure mark.
    static let disclosureGap: CGFloat = 10
    /// "TECHNICAL ▸"'s tap area reaches this far above and below the label (the Edge is a touch screen).
    static let disclosureTouchInset: CGFloat = 8
    /// Between an overview sources line's provider tag and its text.
    static let problemGap: CGFloat = 12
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
