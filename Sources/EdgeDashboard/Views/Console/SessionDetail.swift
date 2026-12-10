import SwiftUI
import DashboardCore

/// Any session that is not a request (design §4), by its state: working (P3) shows the last operation; a ready answer
/// (P2) its completion time (no preview of the answer, and no button: bringing the host app forward cannot show the
/// answer); an error (P1) its category
/// (`StopFailureKind`, with the details when the Claude relay sent them) and its time. Then, for all of them, this
/// session's tokens of today when it has some, its RECENT ACTIVITY and the collapsed TECHNICAL section (process,
/// folder, liveness), each on its own card. Title and state pill on top, the facts under a divider; RECENT ACTIVITY
/// drops rows so TECHNICAL stays in view, and the middle scrolls only past that (`DetailFittingBody`); "OPEN SESSION"
/// stays at the bottom, except on a ready answer.
struct SessionDetail: View {
    let session: SessionSnapshot
    /// Projected (`VisibleProjection`): the request texts, the tokens of today and the Activity Stream.
    let state: DashboardState
    let now: Date
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
            DetailTitle(session: session, scale: scale)
            DetailStateLine(session: session, now: now, scale: scale)
            DetailDivider(scale: scale)
            DetailFittingBody { recentRows in middle(recentRows: recentRows) }
            if session.state.statusKind != .ready {
                OpenSessionButton(pid: session.openablePID, actions: actions, scale: scale)
            }
        }
    }

    private func middle(recentRows: Int) -> some View {
        VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
            VStack(alignment: .leading, spacing: Theme.Detail.factGap * scale) {
                stateFacts
                if let tokens = state.sessionTokensToday[session.id] {
                    DetailFact(label: Copy.factSessionTokens, text: TokenFormatter.compact(tokens), scale: scale)
                }
            }
            DetailRecentActivity(
                events: state.recentActivity(of: session.id, limit: recentRows), sessions: state.sessions,
                namesSessions: false, now: now, actions: actions, scale: scale
            )
            TechnicalSection(session: session, now: now, scale: scale)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var stateFacts: some View {
        switch session.state.statusKind {
        case .ready:
            DetailFact(label: Copy.factCompleted, text: clockTime(session.state.since), scale: scale)
        case .failed:
            failure
            DetailFact(label: Copy.factFailed, text: clockTime(session.state.since), scale: scale)
        default:
            if let action = session.lastAction {
                DetailFact(label: Copy.factLastAction, text: action, scale: scale)
            }
        }
    }

    /// "ERROR": the category from the relay's text or the stream, with the relay's details. Without either, the
    /// state line's ERROR says it all.
    @ViewBuilder
    private var failure: some View {
        let text = state.requests[session.id].flatMap { $0.kind == .failure ? $0 : nil }
        let kind = state.failureKind(of: session.id)
        if text != nil || kind != nil {
            FailureFact(kind: kind, details: text?.text, scale: scale)
        }
    }

    /// "14:58", "yesterday 23:40", "30/11 14:07".
    private func clockTime(_ date: Date) -> String {
        QuotaFreshnessFormatter.stamp(observedAt: date, now: now)
    }
}
