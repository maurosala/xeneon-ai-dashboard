import SwiftUI
import DashboardCore

/// A session waiting for the user: the title with its provider tag, the state pill with how long it has waited, then
/// under a divider the reason, the request itself when the Claude relay sent it (`RequestTextFacts`), else the tool
/// when the hook gave one, else where to find the content, then the folder; "OPEN SESSION" at the bottom. The facts
/// scroll when they overflow. No approve or answer controls: the dashboard only observes.
struct RequestDetail: View {
    let session: SessionSnapshot
    /// The request text kept in memory (`DashboardState.requests`), if any.
    let request: RequestText?
    let now: Date
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
            DetailTitle(session: session, scale: scale)
            DetailStateLine(session: session, now: now, scale: scale)
            DetailDivider(scale: scale)
            ZoneScroll {
                VStack(alignment: .leading, spacing: Theme.Detail.factGap * scale) {
                    if case .waiting(let reason, _) = session.state {
                        DetailFact(label: Copy.factReason, prose: Copy.waitReason(reason), scale: scale)
                    }
                    content
                    if let cwd = session.cwd { DetailFact(label: Copy.factFolder, text: cwd, scale: scale) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            OpenSessionButton(pid: session.openablePID, actions: actions, scale: scale)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let request {
            RequestTextFacts(text: request, fallbackTool: session.requestTool, scale: scale)
        } else if let tool = session.requestTool {
            DetailFact(label: Copy.factTool, text: tool, tint: Theme.Palette.waiting, scale: scale)
        } else {
            DetailProse(text: Copy.contentInSourceApp, color: Theme.Palette.hotText, scale: scale)
        }
    }
}
