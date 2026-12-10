import SwiftUI
import DashboardCore

/// The middle of a session's detail, built for a number of RECENT ACTIVITY rows: the most rows that fit
/// (`AppConstants.detailRecentEventCount` down to `Theme.Detail.minRecentRows`), so the TECHNICAL heading and
/// "OPEN SESSION" stay in view at 720 high (the Edge is a touch screen with no scroll cue). When even the fewest rows
/// overflow (TECHNICAL open on a short screen) it scrolls at the fewest rows, so the heading stays where it was tapped.
struct DetailFittingBody<Content: View>: View {
    @ViewBuilder let content: (_ recentRows: Int) -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(Self.rowCounts, id: \.self) { rows in content(rows) }
            ZoneScroll { content(Theme.Detail.minRecentRows) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private static var rowCounts: [Int] {
        Array(stride(from: AppConstants.detailRecentEventCount, through: Theme.Detail.minRecentRows, by: -1))
    }
}
