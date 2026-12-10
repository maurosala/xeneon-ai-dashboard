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

/// "WAITING FOR APPROVAL" and "6M" in the state's colour, plus "PROCESS ENDED" / "STALE DATA". A request reads
/// "NEEDS YOU · WAITING FOR APPROVAL". When one line does not fit, the time and the tags go under the state.
struct DetailStateLine: View {
    let session: SessionSnapshot
    let now: Date
    let scale: CGFloat

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Detail.headerGap * scale) {
                state
                timeAndTags
            }
            VStack(alignment: .leading, spacing: Theme.Size.textLineGap * scale) {
                state
                // Under the state's text, past the diamond.
                HStack(spacing: Theme.Detail.headerGap * scale) { timeAndTags }
                    .padding(.leading, (Theme.Row.diamond + Theme.Detail.headerGap) * scale)
            }
        }
    }

    private var kind: SessionStatusKind { session.state.statusKind }

    private var state: some View {
        HStack(spacing: Theme.Detail.headerGap * scale) {
            StateDiamond(kind: kind, scale: scale)
            StateText(
                kind: kind, text: kind.isRequest ? Copy.detailRequestState(kind) : nil, size: Theme.Detail.stateFont,
                tracking: Theme.Detail.stateTracking, scale: scale
            )
        }
    }

    @ViewBuilder
    private var timeAndTags: some View {
        Text(Copy.timeInState(session.timeInState(now: now)))
            .hudMono(Theme.Detail.stateFont, tracking: Theme.Detail.stateTracking, scale: scale)
            .textCase(.uppercase)
            .monospacedDigit()
            .foregroundStyle(kind.isRequest ? Theme.Palette.waiting : Theme.Palette.textMuted)
            .lineLimit(1)
            .fixedSize()
        if session.hasEndedProcess { OutlinedTag(text: Copy.processEnded, scale: scale) }
        if session.isStale { OutlinedTag(text: Copy.staleSession, color: Theme.Palette.staleNote, scale: scale) }
    }
}

/// A labelled fact: "FOLDER" above "~/dev/worker.zero-parser". Long values keep their ends (middle truncation).
struct DetailFact<Value: View>: View {
    let label: String
    let scale: CGFloat
    @ViewBuilder let value: Value

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.factLabelGap * scale) {
            DetailFactLabel(text: label, scale: scale)
            value
                .hudMono(Theme.Detail.factValueFont, tracking: Theme.Detail.factValueTracking, scale: scale)
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(Theme.Detail.factLines)
                .truncationMode(.middle)
        }
    }
}

/// A fact's label ("FOLDER"), also the heading of the detail's sections ("RECENT ACTIVITY", "TECHNICAL ▸").
struct DetailFactLabel: View {
    let text: String
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        Text(text)
            .hudMono(Theme.Detail.factLabelFont, tracking: Theme.Detail.factLabelTracking, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
    }
}

extension DetailFact where Value == Text {
    init(label: String, text: String, scale: CGFloat) {
        self.init(label: label, scale: scale) { Text(text) }
    }
}

/// "OPEN SESSION · Terminal" ("READ ANSWER" on a ready answer) when the session's process runs under a known app
/// (`ProcessAncestry`): brings that app forward. Nothing otherwise.
struct OpenSessionButton: View {
    var title = Copy.openSession
    let pid: Int32?
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        if let pid, let host = actions.hostApplication(pid) {
            Button { host.activate() } label: {
                HStack(spacing: Theme.HUDButton.iconGap * scale) {
                    Image(systemName: Theme.Symbol.openInApp)
                    Text(title)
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
