import SwiftUI

/// Base sizes of the console top bar, console buttons and quota cards, for the 2560×720 strip at scale 1; views
/// multiply them by `LayoutMetrics.scale`.
extension Theme {
    /// The strip along the top, edge to edge on the bar colour (the mockup's header, CSS px × 1.3).
    enum TopBar {
        static let height: CGFloat = 50
        /// Between the bar and the zones below it.
        static let gap: CGFloat = 18
        /// Name ↔ pills ↔ controls.
        static let itemGap: CGFloat = 26
        /// Dot ↔ Mac name.
        static let nameGap: CGFloat = 10.4
        static let pillGap: CGFloat = 10.4
        static let buttonGap: CGFloat = 10.4
        /// The Mac's name: Space Grotesk at the mockup's 18 × 1.3.
        static let nameFont: CGFloat = 23.4
        static let nameTracking: CGFloat = -0.01
        /// The amber capsule around NEEDS YOU while a request is unseen: just outside the pill, layout unchanged.
        static let alertOutlineInset: CGFloat = 4
        static let alertOutlineWidth: CGFloat = 1.5
        static let alertGlow: CGFloat = 8
    }

    /// The mockup's console buttons (top bar, detail header, OPEN SESSION): rounded surface and border, label in
    /// Space Grotesk at 13 × 1.3.
    enum ConsoleButton {
        static let paddingH: CGFloat = 20.8
        static let paddingV: CGFloat = 7.8
        /// `.consoleCompact`: as tall as a section label, so the detail header keeps the zones' line.
        static let compactPaddingV: CGFloat = 1
        static let compactFont: CGFloat = 14.3
        static let radius: CGFloat = 10.4
        static let font: CGFloat = 16.9
        static let tracking: CGFloat = 0.03
        static let iconGap: CGFloat = 6.5
        static let iconSize: CGFloat = 18.2
        /// The surface (`#242B2D`) of a button and of the detail's main action.
        static let surfaceOpacity = 0.7
        static let actionSurfaceOpacity = 0.85
        static let borderOpacity = 0.6
        /// STATISTICS pressed and OPEN SESSION: the working colour's border and fill.
        static let accentBorderOpacity = 0.5
        static let activeFillOpacity = 0.1
        static let pressedFillOpacity = 0.2
        /// An alerting button (SHOW MOST URGENT while a request is unseen): amber border, text, fill and glow.
        static let alertFillOpacity = 0.15
        static let alertGlow: CGFloat = 8
        static let borderWidth: CGFloat = 1
        /// "Aumenta contrasto": a thicker border.
        static let highContrastBorderWidth: CGFloat = 2
    }

    /// One card per visible provider (the mockup's provider card, CSS px × 1.3): header, then ring, readout and burn
    /// box, then a divider over the other window and the model groups. In the wide and medium layouts the cards
    /// share the quota column (`QuotaColumnLayout`); the extra height spreads between the rows.
    enum Quota {
        static let paddingH: CGFloat = 18.2
        static let paddingV: CGFloat = 13
        /// Between the cards.
        static let cardSpacing: CGFloat = 6.5
        /// Least room between the rows of a card; the height a card gets above its minimum spreads between them.
        static let rowGap: CGFloat = 7.8
        static let headerGap: CGFloat = 10.4
        /// The name's line ↔ the tags dropped under it.
        static let headerLineGap: CGFloat = 2
        /// The reading time ↔ ⟳ ↔ ⇄.
        static let stampGap: CGFloat = 5.2
        static let nameFont: CGFloat = 19.5
        static let nameTracking: CGFloat = 0.025
        /// Labels, times, resets, the other window and the group rows.
        static let metaFont: CGFloat = 14.3
        static let metaTracking: CGFloat = 0.02
        static let valueFont: CGFloat = 31
        /// The value's line box is taller than its digits (Space Grotesk ascent and descent): the readout lines
        /// close up by this much on each side of it, as the mockup's `line-height: 1`.
        static let valueLineTrim: CGFloat = 4.3
        /// "AWAITING UPDATE" in place of the value: wraps onto a second line before it shrinks, and never below this.
        static let awaitingFont: CGFloat = 19.5
        static let awaitingMinimumScale: CGFloat = 0.85
        static let awaitingLineLimit = 2
        /// A status line (signed out, not installed, …) in a card.
        static let statusFont: CGFloat = 16
        static let statusTracking: CGFloat = 0.04

        // Ring: the mockup's 56-unit viewBox, radius 22, stroke 4.5, drawn in a 65-point box.
        static let ringBox: CGFloat = 65
        static let ringRadiusShare: CGFloat = 22 / 28
        static let ringLineShare: CGFloat = 4.5 / 28
        static let ringTrackOpacity = 0.45
        /// The arc starts at 12 o'clock.
        static let ringStartDegrees: Double = -90
        /// Ring ↔ readout ↔ burn box.
        static let middleGap: CGFloat = 18.2

        // Burn box
        static let burnPaddingH: CGFloat = 7.8
        static let burnPaddingV: CGFloat = 5.2
        static let burnGap: CGFloat = 5.2
        static let burnRadius: CGFloat = 10.4
        static let burnFillOpacity = 0.6
        static let burnBorderOpacity = 0.3
        static let sparklineHeight: CGFloat = 39
        /// Narrowest the box gets beside the readout: "BURN" and "12%/h" on one line.
        static let burnMinWidth: CGFloat = 130

        // The other window, under a divider
        static let dividerWidth: CGFloat = 1
        static let dividerOpacity = 0.3
        /// Divider ↔ the row under it.
        static let dividerGap: CGFloat = 7.8
        static let secondaryItemGap: CGFloat = 10.4
        static let segmentCount = 10
        static let segmentGap: CGFloat = 2.6
        static let segmentHeight: CGFloat = 9.1
        static let segmentRadius: CGFloat = 3.9
        static let segmentTrackOpacity = 0.6

        /// ⇄'s tap area reaches this far past the symbol on every side (the Edge is a touch screen), layout unchanged.
        static let swapTouchInset: CGFloat = 12
        static let tagPaddingH: CGFloat = 10.4
        static let tagPaddingV: CGFloat = 3.9
        static let tagRadius: CGFloat = 5.2
        static let tagFillOpacity = 0.15
        static let tagBorderOpacity = 0.4
        static let tagBorder: CGFloat = 1
        /// Model groups listed under the other window (Antigravity), at most this many. On the Edge the Antigravity
        /// card with its group rows still fits beside two other cards with readings.
        static let maxGroupRows = 3
        static let groupRowGap: CGFloat = 2.6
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
        /// Least leftover for the stream to open by default (two-line rows are taller: five of them leave about 160).
        static let minimumHeight: CGFloat = 150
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
        static let rowFont: CGFloat = 14.3
        static let rowTracking: CGFloat = 0.06
        static let titleFont: CGFloat = 19.5
        static let titleTracking: CGFloat = 0.01
        static let rowPaddingV: CGFloat = 4
        static let rowSpacing: CGFloat = 2
        static let itemGap: CGFloat = 16
        /// The time column fits "14:05", so the tags line up; "YESTERDAY 23:59" pushes its own row.
        static let timeMinWidth: CGFloat = 56
        /// The provider column fits the "ANTIGRAVITY" tag, so the titles line up.
        static let providerMinWidth: CGFloat = 136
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
