import SwiftUI
import DashboardCore

/// "— SYSTEM OPERATIONAL" over the pills "2 WORKING", "1 READY", "3 INACTIVE" (design §4, `SystemOverview`): the
/// detail when it follows no session (nothing to supervise, supervision off). While a request or a recent error waits
/// the title is "ATTENTION REQUIRED" in amber and "1 NEEDS YOU", "1 ERROR" come first. The counts have their own line, as a
/// session's state does, so a narrow panel never drops the title. Then the sources (each integration problem in the
/// quota card's words, or "All sources connected"), this Mac's tokens of today and the latest state changes, whose
/// rows pin their session on tap.
/// The statistics stay one STATISTICS press away. Everything comes from the projected state: a hidden provider is in
/// none of it.
struct OverviewDetail: View {
    let state: DashboardState
    let groups: SessionGroups
    let now: Date
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        let overview = SystemOverview.make(state, groups: groups)
        VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
            if overview.needsAttention {
                SectionLabel(Copy.attentionRequired, tone: .hot, scale: scale)
            } else {
                SectionLabel(Copy.systemOperational, scale: scale)
            }
            OverviewCounts(overview: overview, scale: scale)
            DetailDivider(scale: scale)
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
            DetailProse(text: Copy.allSourcesConnected, scale: scale)
        } else {
            VStack(alignment: .leading, spacing: Theme.Detail.optionGap * scale) {
                ForEach(problems, id: \.provider) { problem in
                    HStack(spacing: Theme.Detail.problemGap * scale) {
                        ProviderTag(provider: problem.provider, scale: scale)
                            .frame(minWidth: Theme.Activity.providerMinWidth * scale, alignment: .leading)
                        DetailProse(
                            text: Copy.integrationProblem(problem), lineLimit: Theme.Detail.factLines,
                            color: Theme.Palette.hotText, scale: scale
                        )
                    }
                }
            }
        }
    }
}

/// "1 NEEDS YOU", "1 ERROR", "2 WORKING", "1 READY", "3 INACTIVE" as status pills in their state's colour (a request
/// prominent): on one line, else the attention and work counts over the rest, else one per line when the panel is
/// narrow. Requests and errors only when there are some.
private struct OverviewCounts: View {
    let overview: SystemOverview
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        let gap = Theme.Detail.pillGap * scale
        ViewThatFits(in: .horizontal) {
            HStack(spacing: gap) {
                active
                rest
            }
            VStack(alignment: .leading, spacing: gap) {
                HStack(spacing: gap) { active }
                HStack(spacing: gap) { rest }
            }
            VStack(alignment: .leading, spacing: gap) {
                active
                rest
            }
        }
    }

    @ViewBuilder
    private var active: some View {
        if overview.requests > 0 { count(.awaitingApproval, Copy.needsYouCount(overview.requests)) }
        if overview.errors > 0 { count(.failed, Copy.sessionCount(SessionCount(.failed, overview.errors))) }
        count(.working, Copy.sessionCount(SessionCount(.working, overview.working)))
    }

    @ViewBuilder
    private var rest: some View {
        count(.ready, Copy.sessionCount(SessionCount(.ready, overview.ready)))
        count(.idle, Copy.inactiveCount(overview.inactive))
    }

    private func count(_ kind: SessionStatusKind, _ text: String) -> some View {
        StatusPill(text: text, color: Theme.Palette.sessionState(kind, highContrast: increaseContrast), isProminent: kind.isRequest, scale: scale)
    }
}
