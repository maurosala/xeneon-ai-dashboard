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
        static let paddingH: CGFloat = Theme.Size.cardPadding
        /// Compact: only the distance between rows follows `Theme.Size.cardGap`.
        static let paddingV: CGFloat = 5
        static let itemGap: CGFloat = 12
        /// Between the two lines of a row.
        static let lineGap: CGFloat = 2
        static let rowSpacing: CGFloat = Theme.Size.cardGap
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

    /// The detail zone: header, then one console card with the selected session, the statistics or the empty state
    /// (the mockup's detail card, CSS px × 1.3).
    enum Detail {
        static let paddingH: CGFloat = Theme.Size.cardPadding
        static let paddingV: CGFloat = Theme.Size.cardPadding
        static let sectionGap: CGFloat = 15.6
        static let factGap: CGFloat = 10.4
        static let factLabelGap: CGFloat = 5.2
        static let headerGap: CGFloat = 10.4
        /// Between the overview's count pills.
        static let pillGap: CGFloat = 10.4
        /// The title: Space Grotesk at the mockup's 18 × 1.3.
        static let titleFont: CGFloat = 23.4
        static let titleTracking: CGFloat = 0
        /// "AUTO · SUPERVISING" in the header: Space Mono at 11 × 1.3.
        static let supervisionFont: CGFloat = 14.3
        static let supervisionTracking: CGFloat = 0.02
        /// "6M" after the state pill.
        static let ageFont: CGFloat = 14.3
        static let ageTracking: CGFloat = 0.02
        /// Fact labels ("REASON", "FOLDER") and section headings: bold Space Mono at 11 × 1.3.
        static let factLabelFont: CGFloat = 14.3
        static let factLabelTracking: CGFloat = 0.055
        /// Long text (reason, question, plan): Ubuntu at 14 × 1.3.
        static let bodyFont: CGFloat = 18.2
        /// The hairlines between the head, the facts and the action.
        static let dividerOpacity = 0.3
        /// TECHNICAL and RECENT ACTIVITY on their own cards.
        static let sectionPaddingH: CGFloat = 15.6
        static let sectionPaddingV: CGFloat = 10.4
        static let factLines = 3
        /// Fewest RECENT ACTIVITY rows a session's detail drops to so TECHNICAL stays in view (`DetailFittingBody`).
        static let minRecentRows = 1
        /// The panel over the sessions (medium layout): its shadow on what it covers.
        static let overlayShadow: CGFloat = 24
        static let overlayShadowOpacity = 0.7
        /// The opaque ground reaches past the panel, over the glow of the rows below it.
        static let overlayBleed: CGFloat = 16
    }
}

extension Theme.Palette {
    /// The colour of a session state: its dot and its state text.
    /// The idle grey is secondary text, so it brightens under "Aumenta contrasto".
    static func sessionState(_ kind: SessionStatusKind, highContrast: Bool = false) -> Color {
        switch kind {
        case .working: working
        case .awaitingAnswer, .awaitingApproval: waiting
        case .ready: ready
        case .idle: secondaryText(highContrast: highContrast)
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
        case .idle, .toolChanged, .ended: textMuted
        }
    }
}
