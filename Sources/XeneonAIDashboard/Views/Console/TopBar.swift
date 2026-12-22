import SwiftUI
import DashboardCore

/// The console's top strip: a working-colour dot and the Mac's name, the pills "3 WORKING", "1 NEEDS YOU" (prominent
/// while someone waits, outlined in amber while a request is unseen), "1 READY" and "1 ERROR" (only while a recent
/// error waits), all from the projected state, then STATISTICS, ⚙ and the window-mode menu. When it does not fit, the
/// name goes and the controls keep only their symbols. Degraded data is told by the ticker's sync indicator.
struct TopBar: View {
    /// Projected (`VisibleProjection`): the counts follow the visible providers.
    let groups: SessionGroups
    let macName: String
    let actions: ConsoleActions
    @Binding var inactiveMinutes: Int
    /// The detail shows the statistics: STATISTICS is pressed.
    var isStatisticsActive = false
    /// A request arrived that the user has not seen (`ConsoleZones.unseen`): NEEDS YOU is outlined in amber.
    var hasUnseenRequests = false
    var room = false
    var toggleRoom: () -> Void = {}

    @Environment(\.consoleScale) private var scale
    @Environment(\.increaseContrast) private var increaseContrast

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(isCompact: false)
            bar(isCompact: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func bar(isCompact: Bool) -> some View {
        HStack(spacing: Theme.TopBar.itemGap * scale) {
            if !isCompact { name }
            pills
            Spacer(minLength: 0)
            if !isCompact { SystemLoadReadout() }
            TopBarControls(actions: actions, isCompact: isCompact, inactiveMinutes: $inactiveMinutes,
                           isStatisticsActive: isStatisticsActive, room: room, toggleRoom: toggleRoom)
        }
        .lineLimit(1)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var name: some View {
        HStack(spacing: Theme.TopBar.nameGap * scale) {
            StatusDot(color: Theme.Palette.working, pulses: false, scale: scale)
            Text(macName)
                .consoleDisplay(Theme.TopBar.nameFont, tracking: Theme.TopBar.nameTracking, scale: scale)
                .textCase(.uppercase)
                .foregroundStyle(Theme.Palette.textPrimary)
        }
        .fixedSize()
    }

    private var pills: some View {
        let errors = groups.errors.count
        return HStack(spacing: Theme.TopBar.pillGap * scale) {
            StatusPill(text: Copy.workingCount(groups.working.count), color: Theme.Palette.working, scale: scale)
            StatusPill(
                text: Copy.needsYouCount(groups.requests.count),
                color: litColor(Theme.Palette.waiting, isLit: groups.requests.count > 0),
                isProminent: groups.requests.count > 0, scale: scale
            )
            .overlay { if hasUnseenRequests { AlertOutline(scale: scale) } }
            .accessibilityValue(hasUnseenRequests ? Copy.newRequestsWaiting : "")
            StatusPill(
                text: Copy.readyCount(groups.ready.count), color: litColor(Theme.Palette.ready, isLit: groups.ready.count > 0),
                scale: scale
            )
            if errors > 0 {
                StatusPill(text: Copy.sessionCount(SessionCount(.failed, errors)), color: Theme.Palette.error, scale: scale)
            }
        }
    }

    /// A count in its colour while above 0, secondary text otherwise.
    private func litColor(_ color: Color, isLit: Bool) -> Color {
        isLit ? color : Theme.Palette.secondaryText(highContrast: increaseContrast)
    }
}

/// The amber capsule and glow around NEEDS YOU while a request is unseen: just outside the pill, so the bar keeps its
/// layout. Static: it stays on until the request is seen or answered.
private struct AlertOutline: View {
    let scale: CGFloat

    var body: some View {
        Capsule()
            .strokeBorder(Theme.Palette.waiting, lineWidth: Theme.TopBar.alertOutlineWidth * scale)
            .shadow(color: Theme.Palette.hotGlow, radius: Theme.TopBar.alertGlow * scale)
            .padding(-Theme.TopBar.alertOutlineInset * scale)
            .allowsHitTesting(false)
    }
}
