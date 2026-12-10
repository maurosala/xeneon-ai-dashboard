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

    /// One session row: diamond, title, provider tag, state, last action, time in state.
    enum SessionLine {
        static let paddingH: CGFloat = 22
        static let paddingV: CGFloat = 10
        static let itemGap: CGFloat = 18
        /// Between the two lines of a compact row.
        static let lineGap: CGFloat = 6
        static let rowSpacing: CGFloat = 8
        /// A zone narrower than this (base points) lays each row on two lines.
        static let singleLineMinWidth: CGFloat = 1100
        /// Longest a title may grow before truncating, as a share of the row.
        static let titleMaxShare: CGFloat = 0.34
        static let stateFont: CGFloat = 15
        static let stateTracking: CGFloat = 0.14
        static let tagFont: CGFloat = 12
        static let tagTracking: CGFloat = 0.16
        static let tagPaddingH: CGFloat = 8
        static let tagPaddingV: CGFloat = 3
        static let tagBorder: CGFloat = 1
        static let readyGlow: CGFloat = 6
        static let errorGlow: CGFloat = 5
        /// Outline around the pinned row, just outside its panel.
        static let selectionWidth: CGFloat = 2
        static let selectionInset: CGFloat = 5
        static let selectionGlow: CGFloat = 6
        static let selectionOpacity = 0.85
        static let groupHeaderPaddingV: CGFloat = 10
        static let emptyNoteGap: CGFloat = 14
        /// "◉" of the row AUTO shows, in the row's leading padding (`paddingH`) left of the diamond: the row keeps its
        /// layout. Font plus gap stay under `paddingH`.
        static let followedMarkerFont: CGFloat = 13
        static let followedMarkerGap: CGFloat = 5
        /// The NEW tag's one highlight when it appears (Live only): its glow at the peak.
        static let newTagGlow: CGFloat = 10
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
