import SwiftUI
import DashboardCore

/// "— SYSTEM OPERATIONAL" over "◆ 2 WORKING  ◆ 1 READY  ◇ 3 INACTIVE" (design §4, `SystemOverview`): the detail when
/// nothing needs attention, or with supervision off. The counts have their own line, as a session's state does, so
/// a narrow panel never drops the title. Then the sources (each integration problem in the quota card's words, or
/// "All sources connected"), this Mac's tokens of today and the latest events, whose rows pin their session on tap.
/// The statistics stay one STATISTICS press away. Everything comes from the projected state: a hidden provider is in
/// none of it.
struct OverviewDetail: View {
    let state: DashboardState
    let now: Date
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        let overview = SystemOverview.make(state, now: now)
        VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
            SectionLabel(Copy.systemOperational, scale: scale)
            OverviewCounts(overview: overview, scale: scale)
            ZoneScroll {
                VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
                    DetailFact(label: Copy.factSources, scale: scale) { sources(overview.problems) }
                    DetailFact(label: Copy.thisMacToday, text: TokenFormatter.compact(state.todayTotal), scale: scale)
                    DetailRecentActivity(
                        events: overview.recent, sessions: state.sessions, namesSessions: true, now: now,
                        actions: actions, scale: scale
                    )
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func sources(_ problems: [IntegrationProblem]) -> some View {
        if problems.isEmpty {
            Text(Copy.allSourcesConnected)
        } else {
            VStack(alignment: .leading, spacing: Theme.Detail.optionGap * scale) {
                ForEach(problems, id: \.provider) { problem in
                    HStack(spacing: Theme.Detail.problemGap * scale) {
                        ProviderTag(provider: problem.provider, scale: scale)
                            .frame(minWidth: Theme.Activity.providerMinWidth * scale, alignment: .leading)
                        Text(Copy.integrationProblem(problem))
                            .foregroundStyle(Theme.Palette.hotText)
                            .truncationMode(.tail)
                    }
                }
            }
        }
    }
}

/// "◆ 2 WORKING  ◆ 1 READY  ◇ 3 INACTIVE", each count in its state's colour, on one line or one per line when the
/// panel is narrow.
private struct OverviewCounts: View {
    let overview: SystemOverview
    let scale: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Detail.headerGap * scale) { counts }
            VStack(alignment: .leading, spacing: Theme.Size.textLineGap * scale) { counts }
        }
    }

    @ViewBuilder
    private var counts: some View {
        count(.working, Copy.sessionCount(SessionCount(.working, overview.working)))
        count(.ready, Copy.sessionCount(SessionCount(.ready, overview.ready)))
        count(.idle, Copy.inactiveCount(overview.inactive))
    }

    private func count(_ kind: SessionStatusKind, _ text: String) -> some View {
        HStack(spacing: Theme.Detail.headerGap * scale) {
            StateDiamond(kind: kind, scale: scale)
            StateText(
                kind: kind, text: text, size: Theme.Detail.stateFont, tracking: Theme.Detail.stateTracking, scale: scale
            )
        }
    }
}
