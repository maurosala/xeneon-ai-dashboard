import SwiftUI
import DashboardCore

/// One session on a glass panel: status diamond, project, provider tag, last action / wait reason, duration.
/// Waiting rows are warm with a pulsing glow (the one warm signal); idle rows are dimmed as a whole.
struct SessionRow: View {
    let session: SessionSnapshot
    let now: Date
    let scale: CGFloat
    /// Row width, used to keep long project names from crowding out the action text.
    let width: CGFloat

    private var projectMaxWidth: CGFloat {
        min(Theme.Size.projectMaxWidth * scale, width * Theme.Proportion.projectMaxOfRow)
    }

    private var isWaiting: Bool { session.state.isWaiting }

    var body: some View {
        HStack(spacing: Theme.Size.rowItemGap * scale) {
            StatusDiamond(state: session.state, scale: scale)
            Text(session.project)
                .hudDisplay(Theme.FontSize.project, tracking: Theme.Tracking.project, scale: scale)
                .foregroundStyle(isWaiting ? Theme.Palette.hotTitle : Theme.Palette.textPrimary)
                .frame(maxWidth: projectMaxWidth, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            ProviderTag(provider: session.provider, scale: scale)
            Text(detail)
                .hudMono(Theme.FontSize.action, tracking: Theme.Tracking.action, scale: scale)
                .foregroundStyle(isWaiting ? Theme.Palette.hotText : Theme.Palette.textMuted)
                .frame(minWidth: Theme.Size.detailMinWidth * scale, maxWidth: .infinity, alignment: .leading)
            duration
        }
        .lineLimit(1)
        .padding(.horizontal, Theme.Size.rowPadding * scale)
        .frame(maxHeight: .infinity)
        .glassPanel(isWaiting ? .hot : .cool, scale: scale)
        .background { if isWaiting { WaitingPulse(scale: scale) } }
        .opacity(session.state.isIdle ? Theme.Opacity.idleRow : 1)
    }

    private var duration: some View {
        let elapsed = DurationFormatter.short(now.timeIntervalSince(session.state.since))
        return Text(isWaiting ? Copy.waitingFor(elapsed) : elapsed)
            .hudMono(Theme.FontSize.time, tracking: Theme.Tracking.time, scale: scale)
            .monospacedDigit()
            .foregroundStyle(isWaiting ? Theme.Palette.waiting : Theme.Palette.textMuted)
            .shadow(color: isWaiting ? Theme.Palette.hotGlow : .clear, radius: Theme.Row.timeGlow * scale)
            .fixedSize()
    }

    private var detail: String {
        switch session.state {
        case .waiting(let reason, _): Copy.waitDetail(reason, lastAction: session.lastAction)
        case .working: session.lastAction ?? ""
        case .ready: session.lastAction ?? Copy.readyAnswer
        case .idle, .failed, .unknown: session.lastAction ?? Copy.idle
        }
    }
}

/// Session status: a glowing warm diamond (waiting), a glowing cyan one (working), a muted outline (idle).
private struct StatusDiamond: View {
    let state: SessionState
    let scale: CGFloat

    var body: some View {
        shape.frame(width: Theme.Row.diamond * scale, height: Theme.Row.diamond * scale)
    }

    @ViewBuilder
    private var shape: some View {
        switch state {
        case .waiting:
            Diamond().fill(Theme.Palette.waiting)
                .shadow(color: Theme.Palette.waiting, radius: Theme.Row.waitingGlow * scale)
        case .working:
            Diamond().fill(Theme.Palette.working)
                .shadow(color: Theme.Palette.working, radius: Theme.Row.workingGlow * scale)
        case .ready, .idle, .failed, .unknown:
            Diamond().strokeBorder(Theme.Palette.idle, lineWidth: Theme.Row.idleDiamondBorder * scale)
        }
    }
}

/// Provider name as an outlined mono tag in the provider color.
private struct ProviderTag: View {
    let provider: Provider
    let scale: CGFloat

    var body: some View {
        let color = Theme.Palette.provider(provider)
        Text(Copy.providerName(provider))
            .hudMono(Theme.FontSize.tag, tracking: Theme.Tracking.tag, scale: scale)
            .textCase(.uppercase)
            .foregroundStyle(color)
            .padding(.horizontal, Theme.Row.tagPaddingH * scale)
            .padding(.vertical, Theme.Row.tagPaddingV * scale)
            .overlay { Rectangle().strokeBorder(color, lineWidth: Theme.Row.tagBorder * scale) }
            .opacity(Theme.Opacity.tag)
            .fixedSize()
    }
}
