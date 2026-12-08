import SwiftUI
import DashboardCore

/// One session: status dot, project, provider tag, last action / wait reason, duration.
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
            dot
            Text(session.project)
                .font(.dashboard(Theme.FontSize.body, scale: scale, weight: .semibold))
                .foregroundStyle(Theme.Palette.textPrimary)
                .frame(maxWidth: projectMaxWidth, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            ProviderTag(provider: session.provider, scale: scale)
            Text(detail)
                .foregroundStyle(Theme.Palette.textMuted)
                .frame(minWidth: Theme.Size.detailMinWidth * scale, maxWidth: .infinity, alignment: .leading)
            Text(duration)
                .font(.dashboard(Theme.FontSize.body, scale: scale, weight: isWaiting ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isWaiting ? Theme.Palette.waiting : Theme.Palette.textMuted)
                .fixedSize()
        }
        .font(.dashboard(Theme.FontSize.body, scale: scale))
        .lineLimit(1)
        .padding(.horizontal, Theme.Size.rowPadding * scale)
        .frame(maxHeight: .infinity)
        .background(background)
    }

    private var dot: some View {
        let color = dotColor
        return Circle()
            .fill(color)
            .frame(width: Theme.Size.dot * scale, height: Theme.Size.dot * scale)
            .shadow(color: isWaiting ? color : .clear, radius: Theme.Size.waitingGlow * scale)
    }

    private var background: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Size.cornerRadius * scale)
        return shape
            .fill(isWaiting ? Theme.Palette.waitingSurface : Theme.Palette.surface)
            .overlay(shape.strokeBorder(isWaiting ? Theme.Palette.waiting : .clear, lineWidth: Theme.Size.waitingStroke * scale))
    }

    private var dotColor: Color {
        switch session.state {
        case .waiting: Theme.Palette.waiting
        case .working: Theme.Palette.working
        case .idle: Theme.Palette.idle
        }
    }

    private var detail: String {
        switch session.state {
        case .waiting(let reason, _): Copy.waitDetail(reason, lastAction: session.lastAction)
        case .working: session.lastAction ?? ""
        case .idle: session.lastAction ?? Copy.idle
        }
    }

    private var duration: String {
        let elapsed = DurationFormatter.short(now.timeIntervalSince(session.state.since))
        return isWaiting ? Copy.waitingFor(elapsed) : elapsed
    }
}

private struct ProviderTag: View {
    let provider: Provider
    let scale: CGFloat

    var body: some View {
        Text(Copy.providerName(provider))
            .font(.dashboard(Theme.FontSize.tag, scale: scale))
            .foregroundStyle(Theme.Palette.tagText)
            .padding(.horizontal, Theme.Size.tagPaddingH * scale)
            .padding(.vertical, Theme.Size.tagPaddingV * scale)
            .background(Theme.Palette.track, in: RoundedRectangle(cornerRadius: Theme.Size.tagCorner * scale))
            .fixedSize()
    }
}
