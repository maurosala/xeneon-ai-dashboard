import SwiftUI
import DashboardCore

/// A session waiting for the user: project and agent, the state and how long it has waited, the reason, the request
/// itself when the Claude relay sent it (`RequestTextFacts`), else the tool when the hook gave one, else where to find
/// the content, then the folder and "OPEN SESSION". The facts scroll when they overflow. No approve or answer
/// controls: the dashboard only observes.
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
            ZoneScroll {
                VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
                    if case .waiting(let reason, _) = session.state {
                        DetailFact(label: Copy.factReason, text: Copy.waitReason(reason), scale: scale)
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
            DetailFact(label: Copy.factTool, scale: scale) { CommandBox(text: tool, scale: scale) }
        } else {
            Text(Copy.contentInSourceApp)
                .hudMono(Theme.Detail.factValueFont, tracking: Theme.Detail.factValueTracking, scale: scale)
                .foregroundStyle(Theme.Palette.hotText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
