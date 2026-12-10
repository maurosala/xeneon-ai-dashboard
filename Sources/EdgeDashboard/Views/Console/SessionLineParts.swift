import SwiftUI
import DashboardCore

/// Session state as a diamond in its colour: filled and glowing while something happens (request, work, ready
/// answer, error), an outline when idle or not updated.
struct StateDiamond: View {
    let kind: SessionStatusKind
    let scale: CGFloat

    var body: some View {
        let color = Theme.Palette.sessionState(kind)
        Group {
            switch kind {
            case .awaitingAnswer, .awaitingApproval:
                Diamond().fill(color).shadow(color: color, radius: Theme.Row.waitingGlow * scale)
            case .working:
                Diamond().fill(color).shadow(color: color, radius: Theme.Row.workingGlow * scale)
            case .ready:
                Diamond().fill(color).shadow(color: color, radius: Theme.SessionLine.readyGlow * scale)
            case .failed:
                Diamond().fill(color).shadow(color: color, radius: Theme.SessionLine.errorGlow * scale)
            case .idle, .unknown:
                Diamond().strokeBorder(color, lineWidth: Theme.Row.idleDiamondBorder * scale)
            }
        }
        .frame(width: Theme.Row.diamond * scale, height: Theme.Row.diamond * scale)
    }
}

/// "ATTENDE AUTORIZZAZIONE": the state, always written, in its colour.
struct StateText: View {
    let kind: SessionStatusKind
    var size = Theme.SessionLine.stateFont
    var tracking = Theme.SessionLine.stateTracking
    let scale: CGFloat

    var body: some View {
        Text(Copy.sessionState(kind))
            .hudMono(size, tracking: tracking, scale: scale, weight: .semibold)
            .textCase(.uppercase)
            .foregroundStyle(Theme.Palette.sessionState(kind))
            .fixedSize()
    }
}

/// Provider name as a solid chip in the provider colour, with white text.
struct ProviderTag: View {
    let provider: Provider
    let scale: CGFloat

    var body: some View {
        Text(Copy.providerName(provider))
            .hudMono(Theme.SessionLine.tagFont, tracking: Theme.SessionLine.tagTracking, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(Theme.SessionLine.providerTagText)
            .padding(.horizontal, Theme.SessionLine.tagPaddingH * scale)
            .padding(.vertical, Theme.SessionLine.tagPaddingV * scale)
            .background {
                Rectangle().fill(
                    Theme.Palette.provider(provider).mix(with: .black, by: Theme.SessionLine.providerTagFillDarken)
                )
            }
            .fixedSize()
    }
}

/// "PROCESSO TERMINATO", "DATI DATATI": small muted outlined tags after the action.
struct OutlinedTag: View {
    let text: String
    var color = Theme.Palette.textMuted
    let scale: CGFloat

    var body: some View {
        Text(text)
            .hudMono(Theme.SessionLine.tagFont, tracking: Theme.SessionLine.tagTracking, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .padding(.horizontal, Theme.SessionLine.tagPaddingH * scale)
            .padding(.vertical, Theme.SessionLine.tagPaddingV * scale)
            .overlay { Rectangle().strokeBorder(color, lineWidth: Theme.SessionLine.tagBorder * scale) }
            .fixedSize()
    }
}

/// The outline around the pinned row, just outside its panel: white and glowing, whatever the row's tone.
struct SelectionOutline: View {
    let scale: CGFloat

    var body: some View {
        Rectangle()
            .strokeBorder(
                Theme.Palette.selection.opacity(Theme.SessionLine.selectionOpacity),
                lineWidth: Theme.SessionLine.selectionWidth * scale
            )
            .shadow(color: Theme.Palette.selection, radius: Theme.SessionLine.selectionGlow * scale)
            .padding(-Theme.SessionLine.selectionInset * scale)
            .allowsHitTesting(false)
    }
}
