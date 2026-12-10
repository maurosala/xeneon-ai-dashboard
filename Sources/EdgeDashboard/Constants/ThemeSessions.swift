import SwiftUI
import DashboardCore

/// Base sizes of the sessions zone, the detail panel and the zone split, for the 2560×720 strip at scale 1; views
/// multiply them by `LayoutMetrics.scale`.
extension Theme {
    /// Zone widths: fractions of the width left after the paddings and the gaps between zones.
    enum Zones {
        static let wideQuotas: CGFloat = 0.25
        static let wideSessions: CGFloat = 0.50
        static let wideDetail: CGFloat = 0.25
        /// Medium layout: quotas | sessions (the detail slides over the sessions).
        static let mediumQuotas: CGFloat = 0.36
    }

    /// One session card: two lines (dot and title, then tags, state and tool), age and the followed marker on the right.
    enum SessionLine {
        static let paddingH: CGFloat = 16
        static let paddingV: CGFloat = 5
        static let itemGap: CGFloat = 12
        /// Between the two lines of a row.
        static let lineGap: CGFloat = 2
        static let rowSpacing: CGFloat = 6
        /// Longest a title may grow before truncating, as a share of the row.
        static let titleMaxShare: CGFloat = 0.34
        /// Title (Space Grotesk): the mockup's 15 × 1.3.
        static let titleFont: CGFloat = 19.5
        static let titleTracking: CGFloat = 0.01
        /// State, tool and age (Space Mono): the mockup's 11 × 1.3.
        static let metaFont: CGFloat = 14.3
        static let metaTracking: CGFloat = 0.06
        static let tagFont: CGFloat = 14.3
        static let tagTracking: CGFloat = 0.1
        static let tagPaddingH: CGFloat = 8
        static let tagPaddingV: CGFloat = 3
        static let tagBorder: CGFloat = 1
        static let readyGlow: CGFloat = 6
        static let errorGlow: CGFloat = 5
        /// Room around the list for the glows that reach outside the cards (followed card, waiting border): the scroll
        /// would clip them.
        static let glowInset: CGFloat = 26
        /// Above and below the list the glow gets less room: the label and the Activity header sit there.
        static let glowInsetV: CGFloat = 10
        /// Quota cards: room for the filtering card's glow.
        static let selectionInset: CGFloat = 5
        static let groupHeaderPaddingV: CGFloat = 6
        static let emptyNoteGap: CGFloat = 14
        /// "◉" of the row AUTO shows, left of the age.
        static let followedMarkerFont: CGFloat = 14.3
        /// The NEW tag's one highlight when it appears (Live only): its glow at the peak.
        static let newTagGlow: CGFloat = 10
        /// The NEW tag: amber fill, dark text.
        static let newTagRadius: CGFloat = 5.2
        static let newTagPaddingH: CGFloat = 10.4
        static let newTagPaddingV: CGFloat = 3.9
    }

    /// The detail zone: header, then one glass panel with the selected session, the statistics or the empty state.
    enum Detail {
        static let paddingH: CGFloat = 26
        static let paddingV: CGFloat = 22
        static let sectionGap: CGFloat = 18
        static let factGap: CGFloat = 12
        static let factLabelGap: CGFloat = 4
        static let headerGap: CGFloat = 16
        static let titleFont: CGFloat = 34
        static let titleTracking: CGFloat = 0.06
        static let stateFont: CGFloat = 18
        static let stateTracking: CGFloat = 0.14
        static let factLabelFont: CGFloat = 12
        static let factLabelTracking: CGFloat = 0.24
        static let factValueFont: CGFloat = 18
        static let factValueTracking: CGFloat = 0.02
        static let commandFont: CGFloat = 20
        static let commandPaddingH: CGFloat = 16
        static let commandPaddingV: CGFloat = 12
        static let commandBorderOpacity = 0.6
        static let commandFillOpacity = 0.1
        /// "AUTO · SUPERVISING".
        static let supervisionFont: CGFloat = 13
        static let supervisionTracking: CGFloat = 0.12
        static let titleGlow: CGFloat = 6
        static let factLines = 3
        /// The panel over the sessions (medium layout): its shadow on what it covers.
        static let overlayShadow: CGFloat = 24
        static let overlayShadowOpacity = 0.7
        /// The opaque ground reaches past the panel, over the glow and brackets of the rows below it.
        static let overlayBleed: CGFloat = 16
    }
}

extension Theme.Palette {
    /// The colour of a session state: its diamond and its state text.
    static func sessionState(_ kind: SessionStatusKind) -> Color {
        switch kind {
        case .working: working
        case .awaitingAnswer, .awaitingApproval: waiting
        case .ready: ready
        case .idle: idle
        case .failed: error
        case .unknown: unknownState
        }
    }

    /// The colour of an Activity Stream line's phrase: the state it entered, muted for a tool change.
    static func activity(_ kind: ActivityKind) -> Color {
        switch kind {
        case .needsApproval, .needsAnswer: waiting
        case .answerReady: ready
        case .startedWorking: working
        case .failed: error
        case .idle: idle
        case .toolChanged, .ended: textMuted
        }
    }
}
