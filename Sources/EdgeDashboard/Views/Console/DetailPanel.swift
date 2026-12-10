import SwiftUI
import DashboardCore

/// "DETAIL": what `DetailSelection` resolved (a request, another session, the overview, the statistics or the
/// no-provider state) on one glass panel, under a header that says, in AUTO, that the panel follows the most urgent
/// request (in MANUAL it says nothing yet: a second tap on the row or STATISTICS goes back). `dismissal` adds ✕
/// (panel over the sessions) or "‹ Sessions" (single column), except on the statistics STATISTICS pinned: a second
/// press of that button goes back. The content cross-fades (0.2 s) when the selected session or the kind of content
/// changes.
struct DetailPanel: View {
    let zones: ConsoleZones
    var dismissal = DetailDismissal.none
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Size.labelGap * scale) {
            DetailHeaderBar(
                // Not alerting yet: the unseen requests reach the console with the MANUAL header.
                header: DetailHeader.make(
                    mode: zones.detailMode, hasProviders: zones.detail != .noProviders, isAlerting: false
                ),
                dismissal: zones.detailMode == .statistics ? .none : dismissal, scale: scale
            )
            content
                // A new identity per selection and content kind, so a change cross-fades, while a refresh of the
                // same content updates in place.
                .id(zones.detail.kind)
                .transition(.opacity)
                .padding(.horizontal, Theme.Detail.paddingH * scale)
                .padding(.vertical, Theme.Detail.paddingV * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .glassPanel(scale: scale)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .eventAnimation(value: zones.detail.kind)
    }

    @ViewBuilder
    private var content: some View {
        switch zones.detail {
        case .session(let session) where session.state.statusKind.isRequest:
            RequestDetail(
                session: session, request: zones.state.requests[session.id], now: zones.now, actions: zones.actions,
                scale: scale
            )
        case .session(let session):
            SessionDetail(
                session: session, request: zones.state.requests[session.id], now: zones.now, actions: zones.actions,
                scale: scale
            )
        case .overview:
            OverviewPlaceholder(state: zones.state, scale: scale)
        case .statistics:
            StatisticsDetail(state: zones.state, scale: scale)
        case .noProviders:
            NoProvidersNotice(actions: zones.actions, scale: scale)
        }
    }
}

/// "‹ SESSIONS" · "— DETAIL" · "Following the most urgent request" (AUTO only) · ✕.
/// When one line does not fit, the follow text goes under the title.
private struct DetailHeaderBar: View {
    let header: DetailHeader
    let dismissal: DetailDismissal
    let scale: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Detail.headerGap * scale) {
                leading
                follow
                trailing
            }
            VStack(alignment: .leading, spacing: Theme.Size.textLineGap * scale) {
                HStack(spacing: Theme.Detail.headerGap * scale) {
                    leading
                    trailing
                }
                follow
            }
        }
        .buttonStyle(.hudCompact)
    }

    private var leading: some View {
        HStack(spacing: Theme.Detail.headerGap * scale) {
            if case .back(let action) = dismissal {
                Button(action: action) {
                    HStack(spacing: Theme.HUDButton.iconGap * scale) {
                        Image(systemName: Theme.Symbol.back)
                        Text(Copy.backToSessions)
                    }
                }
            }
            SectionLabel(Copy.detailTitle, scale: scale).fixedSize()
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var follow: some View {
        switch header {
        case .auto:
            Text(Copy.following)
                .hudMono(Theme.Detail.followFont, tracking: Theme.Detail.followTracking, scale: scale)
                .foregroundStyle(Theme.Palette.textMuted)
                .lineLimit(1)
                .fixedSize()
        case .manual, .hidden:
            EmptyView()
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if case .close(let action) = dismissal {
            Button(action: action) { Image(systemName: Theme.Symbol.close) }
                .accessibilityLabel(Copy.closeDetail)
        }
    }
}

/// The overview until its full detail exists: "— SYSTEM OPERATIONAL // 2 WORKING · 1 READY", on the projected state.
private struct OverviewPlaceholder: View {
    let state: DashboardState
    let scale: CGFloat

    var body: some View {
        let live = SessionGroups.liveCounts(of: state.sessions)
        SectionLabel(
            title: Copy.systemOperational,
            counts: [
                LabelCount(text: Copy.sessionCount(SessionCount(.working, live.working)), tone: .plain),
                LabelCount(text: Copy.sessionCount(SessionCount(.ready, live.ready)), tone: .ready),
            ],
            scale: scale
        )
    }
}
