import SwiftUI
import DashboardCore

/// The selected session's title in DIN (white for a request), with its provider tag.
struct DetailTitle: View {
    let session: SessionSnapshot
    let scale: CGFloat

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Detail.headerGap * scale) {
            Text(session.title)
                .hudDisplay(Theme.Detail.titleFont, tracking: Theme.Detail.titleTracking, scale: scale)
                .foregroundStyle(session.state.statusKind.isRequest ? Theme.Palette.hotTitle : Theme.Palette.textPrimary)
                .shadow(color: Theme.Palette.labelGlow, radius: Theme.Detail.titleGlow * scale)
                .lineLimit(1)
                .truncationMode(.middle)
            ProviderTag(provider: session.provider, scale: scale)
        }
    }
}

/// "ATTENDE AUTORIZZAZIONE · DA 6M" in the state's colour, plus "PROCESSO TERMINATO" / "DATI DATATI".
struct DetailStateLine: View {
    let session: SessionSnapshot
    let now: Date
    let scale: CGFloat

    var body: some View {
        let kind = session.state.statusKind
        HStack(spacing: Theme.Detail.headerGap * scale) {
            StateDiamond(kind: kind, scale: scale)
            StateText(kind: kind, size: Theme.Detail.stateFont, tracking: Theme.Detail.stateTracking, scale: scale)
            Text(Copy.timeInState(session.timeInState(now: now)))
                .hudMono(Theme.Detail.stateFont, tracking: Theme.Detail.stateTracking, scale: scale)
                .textCase(.uppercase)
                .monospacedDigit()
                .foregroundStyle(kind.isRequest ? Theme.Palette.waiting : Theme.Palette.textMuted)
                .lineLimit(1)
            if session.hasEndedProcess { OutlinedTag(text: Copy.processEnded, scale: scale) }
            if session.isStale { OutlinedTag(text: Copy.staleSession, color: Theme.Palette.staleNote, scale: scale) }
        }
    }
}

/// A labelled fact: "CARTELLA" above "~/dev/worker.zero-parser". Long values keep their ends (middle truncation).
struct DetailFact<Value: View>: View {
    let label: String
    let scale: CGFloat
    @ViewBuilder let value: Value

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.factLabelGap * scale) {
            Text(label)
                .hudMono(Theme.Detail.factLabelFont, tracking: Theme.Detail.factLabelTracking, scale: scale)
                .textCase(.uppercase)
                .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
            value
                .hudMono(Theme.Detail.factValueFont, tracking: Theme.Detail.factValueTracking, scale: scale)
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(Theme.Detail.factLines)
                .truncationMode(.middle)
        }
    }
}

extension DetailFact where Value == Text {
    init(label: String, text: String, scale: CGFloat) {
        self.init(label: label, scale: scale) { Text(text) }
    }
}

/// "Apri nell'app" when the session's process runs under a known app (`ProcessAncestry`); nothing otherwise.
struct OpenInAppButton: View {
    let pid: Int32?
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        if let pid, let host = actions.hostApplication(pid) {
            Button { host.activate() } label: {
                HStack(spacing: Theme.HUDButton.iconGap * scale) {
                    Image(systemName: Theme.Symbol.openInApp)
                    Text(Copy.openInApp)
                    Text(Copy.middleDot)
                    Text(host.name).textCase(nil)
                }
            }
            .buttonStyle(.hud)
        }
    }
}

/// A request's tool or command, in mono on a warm outlined strip (`lineLimit` lines at most, cut at the tail).
struct CommandBox: View {
    let text: String
    var lineLimit: Int?
    let scale: CGFloat

    var body: some View {
        Text(text)
            .hudMono(Theme.Detail.commandFont, tracking: Theme.Detail.factValueTracking, scale: scale)
            .foregroundStyle(Theme.Palette.hotTitle)
            .lineLimit(lineLimit)
            .truncationMode(.tail)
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
