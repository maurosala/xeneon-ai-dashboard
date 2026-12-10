import SwiftUI
import DashboardCore

/// "TECHNICAL ▸" in a session's detail (design §4), on its own console card: the diagnostics, collapsed by default.
/// Open, it shows the process (pid and start) when known, the full folder path, the liveness and the session name
/// when it differs from the title. A tap on the heading opens or closes it, saving the choice
/// (`ConsolePreferencesKeys.technicalExpanded`) for every session and layout, like "Inactive and ended" and
/// "Recent activity".
struct TechnicalSection: View {
    let session: SessionSnapshot
    let now: Date
    let scale: CGFloat

    @AppStorage(ConsolePreferencesKeys.technicalExpanded) private var isExpanded = false
    @Environment(\.stopsMotion) private var stopsMotion

    var body: some View {
        DetailSectionCard(scale: scale) {
            VStack(alignment: .leading, spacing: Theme.Detail.factGap * scale) {
                heading
                if isExpanded { facts }
            }
        }
    }

    private var heading: some View {
        Button {
            withAnimation(.consoleEvent(stopsMotion: stopsMotion)) { isExpanded.toggle() }
        } label: {
            HStack(spacing: Theme.Detail.disclosureGap * scale) {
                DetailFactLabel(text: Copy.technical, scale: scale)
                DetailFactLabel(text: Copy.disclosure(isExpanded: isExpanded), scale: scale)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, Theme.Detail.disclosureTouchInset * scale)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -Theme.Detail.disclosureTouchInset * scale)
        .accessibilityLabel(Copy.technical)
        .accessibilityValue(Copy.disclosureValue(isExpanded: isExpanded))
        .accessibilityAddTraits(isExpanded ? [.isHeader, .isSelected] : .isHeader)
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: Theme.Detail.factGap * scale) {
            if let pid = session.openablePID {
                DetailFact(
                    label: Copy.factProcess,
                    text: Copy.process(pid: pid, startedAt: session.processStartedAt, now: now), scale: scale
                )
            }
            if let cwd = session.cwd { DetailFact(label: Copy.factFolder, text: cwd, scale: scale) }
            DetailFact(label: Copy.factLiveness, text: Copy.liveness(session.liveness, now: now), scale: scale)
            if let name = session.name, name != session.title {
                DetailFact(label: Copy.factName, text: name, scale: scale)
            }
        }
    }
}
