import SwiftUI
import DashboardCore

/// A session waiting for the user: project and agent, the state and how long it has waited, the reason, the command
/// when the hook gave one (otherwise where to find the content), and "Apri nell'app". No approve or answer controls:
/// the dashboard only observes.
struct RequestDetail: View {
    let session: SessionSnapshot
    let now: Date
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.sectionGap * scale) {
            DetailTitle(session: session, scale: scale)
            DetailStateLine(session: session, now: now, scale: scale)
            if case .waiting(let reason, _) = session.state {
                DetailFact(label: Copy.factReason, text: Copy.waitReason(reason), scale: scale)
            }
            if let command = session.requestContent {
                DetailFact(label: Copy.factCommand, scale: scale) { CommandBox(text: command, scale: scale) }
            } else {
                Text(Copy.contentInSourceApp)
                    .hudMono(Theme.Detail.factValueFont, tracking: Theme.Detail.factValueTracking, scale: scale)
                    .foregroundStyle(Theme.Palette.hotText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let cwd = session.cwd { DetailFact(label: Copy.factFolder, text: cwd, scale: scale) }
            Spacer(minLength: 0)
            OpenInAppButton(pid: session.openablePID, actions: actions, scale: scale)
        }
    }
}

/// The command of a permission request, in mono on a warm outlined strip.
private struct CommandBox: View {
    let text: String
    let scale: CGFloat

    var body: some View {
        Text(text)
            .hudMono(Theme.Detail.commandFont, tracking: Theme.Detail.factValueTracking, scale: scale)
            .foregroundStyle(Theme.Palette.hotTitle)
            .padding(.horizontal, Theme.Detail.commandPaddingH * scale)
            .padding(.vertical, Theme.Detail.commandPaddingV * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Palette.waiting.opacity(Theme.Detail.commandFillOpacity))
            .overlay {
                Rectangle().strokeBorder(
                    Theme.Palette.waiting.opacity(Theme.Detail.commandBorderOpacity), lineWidth: Theme.Glass.borderWidth * scale
                )
            }
    }
}
