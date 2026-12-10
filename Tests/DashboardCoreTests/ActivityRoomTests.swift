import Foundation
import Testing
@testable import DashboardCore

/// Base points at scale 1: stream at least 200 to open by default, list floor 100, open stream at least 65, gap 16.
private let metrics = ActivityRoom.Metrics(minimum: 200, gap: 16, listFloor: 100, openMinimum: 65)

private func stream(
    column: CGFloat = 580, listIdeal: CGFloat, saved: Bool? = nil, opensByDefault: Bool = true
) -> CGFloat? {
    ActivityRoom.streamHeight(
        column: column, listIdeal: listIdeal, metrics: metrics, savedChoice: saved, opensByDefault: opensByDefault
    )
}

@Suite struct ActivityRoomTests {
    /// The list has priority: the stream takes all the list leaves over, so no empty band stays under it.
    @Test func streamTakesTheLeftoverSpace() {
        #expect(stream(listIdeal: 300) == 264)
        #expect(stream(listIdeal: 100) == 464)
        #expect(stream(column: 1000, listIdeal: 100) == 884)
    }

    /// With no saved choice and less than the minimum left over, the stream starts collapsed (a full Edge list).
    @Test func collapsedWhenTheLeftoverIsBelowTheMinimum() {
        #expect(stream(listIdeal: 400) == nil)
        #expect(stream(listIdeal: 900) == nil)
    }

    /// Medium and narrow start collapsed, however much room is left.
    @Test func collapsedByDefaultOutsideTheWideLayout() {
        #expect(stream(listIdeal: 100, opensByDefault: false) == nil)
    }

    /// The user's choice wins in every layout: closed stays closed, open opens even where the default is collapsed.
    @Test func savedChoiceWinsOverTheDefault() {
        #expect(stream(listIdeal: 100, saved: false) == nil)
        #expect(stream(listIdeal: 100, saved: true, opensByDefault: false) == 464)
    }

    /// Opened by hand in a short column, the stream takes the minimum but leaves the list its header and one row.
    @Test func handOpenedStreamLeavesTheListOneRow() {
        #expect(stream(listIdeal: 900, saved: true) == 200)
        #expect(stream(column: 276, listIdeal: 900, saved: true) == 160)
    }

    /// No room even for the stream's header and one row: collapsed, whatever the choice.
    @Test func collapsedWhenNotEvenOneRowFits() {
        #expect(stream(column: 160, listIdeal: 900, saved: true) == nil)
    }
}
