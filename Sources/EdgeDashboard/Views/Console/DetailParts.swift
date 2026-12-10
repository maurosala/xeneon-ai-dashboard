import SwiftUI
import DashboardCore

/// The selected session's title in Space Grotesk, with its provider tag at the right.
struct DetailTitle: View {
    let session: SessionSnapshot
    let scale: CGFloat

    var body: some View {
        HStack(alignment: .center, spacing: Theme.Detail.headerGap * scale) {
            Text(session.title)
                .consoleDisplay(Theme.Detail.titleFont, tracking: Theme.Detail.titleTracking, scale: scale)
                .foregroundStyle(Theme.Palette.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            ProviderTag(provider: session.provider, scale: scale)
        }
    }
}

/// The state as a pill ("WAITING FOR APPROVAL", a request "NEEDS YOU · WAITING FOR APPROVAL") with "6M" in the
/// state's colour, plus "PROCESS ENDED" / "STALE DATA". When one line does not fit, the time and the tags go under
/// the pill.
struct DetailStateLine: View {
    let session: SessionSnapshot
    let now: Date
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Detail.headerGap * scale) {
                pill
                timeAndTags
            }
            VStack(alignment: .leading, spacing: Theme.Size.textLineGap * scale) {
                pill
                HStack(spacing: Theme.Detail.headerGap * scale) { timeAndTags }
            }
        }
    }

    private var kind: SessionStatusKind { session.state.statusKind }

    private var pill: some View {
        StatusPill(
            text: kind.isRequest ? Copy.detailRequestState(kind) : Copy.sessionState(kind),
            color: Theme.Palette.sessionState(kind, highContrast: increaseContrast), isProminent: kind.isRequest, scale: scale
        )
    }

    @ViewBuilder
    private var timeAndTags: some View {
        Text(Copy.timeInState(session.timeInState(now: now)))
            .consoleMono(Theme.Detail.ageFont, tracking: Theme.Detail.ageTracking, scale: scale)
            .textCase(.uppercase)
            .monospacedDigit()
            .foregroundStyle(Theme.Palette.sessionState(kind, highContrast: increaseContrast))
            .lineLimit(1)
            .fixedSize()
        if session.hasEndedProcess { OutlinedTag(text: Copy.processEnded, scale: scale) }
        if session.isStale { OutlinedTag(text: Copy.staleSession, color: Theme.Palette.staleNote, scale: scale) }
    }
}

/// A labelled fact: "FOLDER" in bold mono over its value. The convenience initialisers put a technical value in a
/// `FieldBox` (long values keep their ends: middle truncation) and long text (a reason, a question) in Ubuntu.
struct DetailFact<Value: View>: View {
    let label: String
    let scale: CGFloat
    @ViewBuilder let value: Value

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.factLabelGap * scale) {
            DetailFactLabel(text: label, scale: scale)
            value
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension DetailFact where Value == DetailField {
    /// A technical value in a `FieldBox`, amber-bordered for a request's tool and command (`tint`).
    init(label: String, text: String, tint: Color? = nil, lineLimit: Int = Theme.Detail.factLines, scale: CGFloat) {
        self.init(label: label, scale: scale) {
            DetailField(text: text, tint: tint, lineLimit: lineLimit, scale: scale)
        }
    }
}

extension DetailFact where Value == DetailProse {
    /// Long text in Ubuntu: a reason, a question, a plan, a message.
    init(label: String, prose: String, lineLimit: Int? = nil, scale: CGFloat) {
        self.init(label: label, scale: scale) { DetailProse(text: prose, lineLimit: lineLimit, scale: scale) }
    }
}

/// A fact's value in a `FieldBox`, at most `lineLimit` lines, cut in the middle.
struct DetailField: View {
    let text: String
    var tint: Color?
    var lineLimit = Theme.Detail.factLines
    let scale: CGFloat

    var body: some View {
        FieldBox(text: text, tint: tint, scale: scale)
            .lineLimit(lineLimit)
            .truncationMode(.middle)
    }
}

/// Long text of the detail in Ubuntu (reason, question, option, plan, message), cut at the tail past `lineLimit`.
struct DetailProse: View {
    let text: String
    var lineLimit: Int?
    var color = Theme.Palette.textPrimary
    let scale: CGFloat

    var body: some View {
        Text(text)
            .font(.consoleBody(size: Theme.Detail.bodyFont, scale: scale))
            .foregroundStyle(color)
            .lineLimit(lineLimit)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A fact's label ("FOLDER"), also the heading of the detail's sections ("RECENT ACTIVITY", "TECHNICAL ▸").
struct DetailFactLabel: View {
    let text: String
    let scale: CGFloat

    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        Text(text)
            .consoleMono(Theme.Detail.factLabelFont, tracking: Theme.Detail.factLabelTracking, scale: scale, weight: .bold)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.secondaryText(highContrast: increaseContrast))
    }
}

/// The hairline between the detail's head (title and state), its facts and its action.
struct DetailDivider: View {
    let scale: CGFloat

    var body: some View {
        Rectangle()
            .fill(Theme.Palette.borderBase.opacity(Theme.Detail.dividerOpacity))
            .frame(height: Theme.Component.cardBorderWidth * scale)
    }
}

/// A section of the detail on its own console card ("TECHNICAL ▸", "RECENT ACTIVITY").
struct DetailSectionCard<Content: View>: View {
    let scale: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, Theme.Detail.sectionPaddingH * scale)
            .padding(.vertical, Theme.Detail.sectionPaddingV * scale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .consoleCard(scale: scale)
    }
}

/// "OPEN SESSION · Terminal" ("READ ANSWER" on a ready answer), full width under a divider, when the session's process
/// runs under a known app (`ProcessAncestry`): brings that app forward. Nothing otherwise.
struct OpenSessionButton: View {
    var title = Copy.openSession
    let pid: Int32?
    let actions: ConsoleActions
    let scale: CGFloat

    var body: some View {
        if let pid, let host = actions.hostApplication(pid) {
            VStack(spacing: Theme.Detail.sectionGap * scale) {
                DetailDivider(scale: scale)
                Button { host.activate() } label: {
                    HStack(spacing: Theme.ConsoleButton.iconGap * scale) {
                        Image(systemName: Theme.Symbol.openInApp)
                        Text(title)
                        Text(Copy.middleDot)
                        Text(host.name).textCase(nil)
                    }
                }
                .buttonStyle(.consoleAction)
            }
        }
    }
}
