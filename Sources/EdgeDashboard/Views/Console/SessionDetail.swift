import SwiftUI
import DashboardCore

/// Any session that is not a request (working, ready, idle, failed, not updated): its state and time in it, the API
/// error that ended a failed Claude turn (`FailureFact`, when the relay sent it), the last action, the folder, the process (pid and start) when known, the session name when it differs from the title, and
/// "Apri nell'app".
struct SessionDetail: View {
    let session: SessionSnapshot
    /// The request text kept in memory (`DashboardState.requests`): only a failure is shown here.
    let request: RequestText?
    let now: Date
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
            DetailTitle(session: session, scale: scale)
            DetailStateLine(session: session, now: now, scale: scale)
            VStack(alignment: .leading, spacing: Theme.Detail.factGap * scale) {
                if let request, request.kind == .failure { FailureFact(text: request, scale: scale) }
                if let action = session.lastAction {
                    DetailFact(label: Copy.factLastAction, text: action, scale: scale)
                }
                if let cwd = session.cwd { DetailFact(label: Copy.factFolder, text: cwd, scale: scale) }
                if let pid = session.openablePID {
                    DetailFact(
                        label: Copy.factProcess,
                        text: Copy.process(pid: pid, startedAt: session.processStartedAt, now: now), scale: scale
                    )
                }
                if let name = session.name, name != session.title {
                    DetailFact(label: Copy.factName, text: name, scale: scale)
                }
            }
            Spacer(minLength: 0)
            OpenInAppButton(pid: session.openablePID, actions: actions, scale: scale)
        }
    }
}
