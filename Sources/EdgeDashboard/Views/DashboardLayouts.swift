import SwiftUI
import DashboardCore

// Interim (Task 6): the quota zone replaces the limits column; Task 7 assembles the final three zones.

/// Wide (Xeneon Edge): quotas | sessions | statistics.
struct ThreeColumnLayout: View {
    let state: DashboardState
    let quotas: QuotaZoneInput
    let now: Date
    let size: CGSize
    let scale: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Size.columnGap * scale) {
            QuotaZone(input: quotas, scale: scale)
                .frame(width: size.width * Theme.Proportion.wideQuotas)
            SessionsColumn(state: state, filter: .all, now: now, scale: scale)
            StatsColumn(state: state, scale: scale)
                .frame(width: size.width * Theme.Proportion.wideStats)
        }
    }
}

/// Medium: quotas above statistics | sessions.
struct TwoColumnLayout: View {
    let state: DashboardState
    let quotas: QuotaZoneInput
    let now: Date
    let size: CGSize
    let scale: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Size.columnGap * scale) {
            VStack(alignment: .leading, spacing: Theme.Size.sectionGap * scale) {
                QuotaZone(input: quotas, scale: scale)
                StatsColumn(state: state, scale: scale)
            }
            .frame(width: size.width * Theme.Proportion.mediumLeft)
            SessionsColumn(state: state, filter: .all, now: now, scale: scale)
        }
    }
}

/// Narrow: waiting sessions, quotas, other sessions, statistics.
struct SingleColumnLayout: View {
    let state: DashboardState
    let quotas: QuotaZoneInput
    let now: Date
    let size: CGSize
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.columnGap * scale) {
            if state.sessions.contains(where: { $0.state.isWaiting }) {
                SessionsColumn(
                    state: state, filter: .waiting, now: now, scale: scale,
                    rowsHeightLimit: size.height * Theme.Proportion.narrowWaitingMax
                )
            }
            QuotaZone(input: quotas, scale: scale, axis: .horizontal)
            SessionsColumn(state: state, filter: .notWaiting, now: now, scale: scale)
            StatsColumn(state: state, scale: scale, showsSweep: false)
                .frame(height: Theme.Size.narrowStatsHeight * scale)
        }
    }
}
