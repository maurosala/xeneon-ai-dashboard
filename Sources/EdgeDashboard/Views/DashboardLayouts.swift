import SwiftUI
import DashboardCore

/// ✕ or "‹ Sessions": hides the detail panel and returns the detail to following the most urgent request, so a row
/// pinned before is no longer outlined once the sessions show again.
@MainActor
private func closeDetail(_ zones: ConsoleZones, _ isDetailPresented: Binding<Bool>) {
    zones.actions.followAutomatically()
    isDetailPresented.wrappedValue = false
}

/// Width of the zones after the gaps between them (`count` zones side by side).
private func usableWidth(_ total: CGFloat, zones count: Int, scale: CGFloat) -> CGFloat {
    max(total - CGFloat(count - 1) * Theme.Size.columnGap * scale, 0)
}

/// Wide (Xeneon Edge): quotas | sessions and their Activity Stream | detail at 20/50/30 of the width left after the
/// gaps; compact quota cards.
struct WideLayout: View {
    let zones: ConsoleZones
    let size: CGSize
    let scale: CGFloat

    var body: some View {
        let width = usableWidth(size.width, zones: 3, scale: scale)
        HStack(alignment: .top, spacing: Theme.Size.columnGap * scale) {
            QuotaZone(input: zones.quotas, scale: scale, style: Theme.Quota.compact)
                .frame(width: width * Theme.Zones.wideQuotas)
            SessionsColumn(
                zones: zones, width: width * Theme.Zones.wideSessions, scale: scale, opensActivity: true,
                showsSettingsButton: false
            )
            .frame(width: width * Theme.Zones.wideSessions)
            DetailPanel(zones: zones, scale: scale)
                .frame(width: width * Theme.Zones.wideDetail)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Medium: quotas | sessions and their Activity Stream (collapsed at first); the detail slides over that column (a row
/// tap or STATISTICS) and closes with ✕.
struct MediumLayout: View {
    let zones: ConsoleZones
    let size: CGSize
    let scale: CGFloat
    @Binding var isDetailPresented: Bool

    var body: some View {
        let width = usableWidth(size.width, zones: 2, scale: scale)
        let sessionsWidth = width * (1 - Theme.Zones.mediumQuotas)
        HStack(alignment: .top, spacing: Theme.Size.columnGap * scale) {
            QuotaZone(input: zones.quotas, scale: scale)
                .frame(width: width * Theme.Zones.mediumQuotas)
            ZStack(alignment: .topLeading) {
                SessionsColumn(zones: zones, width: sessionsWidth, scale: scale, opensActivity: false)
                if isDetailPresented {
                    DetailPanel(zones: zones, dismissal: .close { closeDetail(zones, $isDetailPresented) }, scale: scale)
                        .background { DetailOverlayBackdrop(scale: scale) }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(width: sessionsWidth)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .eventAnimation(value: isDetailPresented)
    }
}

/// Narrow: one column, the quota cards in a row (or a column when they do not fit) above the sessions and their
/// Activity Stream (collapsed at first); the detail takes the whole height, with "‹ Sessions" to go back.
struct NarrowLayout: View {
    let zones: ConsoleZones
    let size: CGSize
    let scale: CGFloat
    @Binding var isDetailPresented: Bool

    var body: some View {
        Group {
            if isDetailPresented {
                DetailPanel(zones: zones, dismissal: .back { closeDetail(zones, $isDetailPresented) }, scale: scale)
                    .transition(.move(edge: .trailing))
            } else {
                VStack(alignment: .leading, spacing: Theme.Size.columnGap * scale) {
                    QuotaZone(input: zones.quotas, scale: scale, axis: .horizontal)
                    SessionsColumn(zones: zones, width: size.width, scale: scale, opensActivity: false)
                }
                .transition(.move(edge: .leading))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .eventAnimation(value: isDetailPresented)
    }
}

/// The center column of every layout: the session list over the Activity Stream (`SessionsColumnLayout`).
private struct SessionsColumn: View {
    let zones: ConsoleZones
    let width: CGFloat
    let scale: CGFloat
    /// Without a saved choice the stream opens when it has the room (the wide layout only).
    let opensActivity: Bool
    var showsSettingsButton = true

    @AppStorage(ConsolePreferencesKeys.activityExpanded) private var savedExpansion: Bool?

    var body: some View {
        SessionsColumnLayout(savedExpansion: savedExpansion, opensActivity: opensActivity, scale: scale) {
            SessionsZone(zones: zones, width: width, scale: scale, showsSettingsButton: showsSettingsButton)
            ActivityZone(zones: zones, width: width, scale: scale)
        }
    }
}

/// Lays the session list, at its ideal height, over the Activity Stream, which gets the height the list leaves over
/// (`ActivityRoom`): open, between `Theme.Activity.minimumHeight` and `maximumHeight`; collapsed, its header right
/// under the list. A list taller than its share scrolls. Synchronous, so the `--render-preview` snapshots lay it out
/// like the window does.
private struct SessionsColumnLayout: Layout {
    let savedExpansion: Bool?
    let opensActivity: Bool
    let scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let list = subviews[0], stream = subviews[1]
        let width = bounds.width, gap = Theme.Activity.zoneGap * scale
        let listIdeal = list.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        let open = ActivityRoom.streamHeight(
            column: bounds.height, listIdeal: listIdeal, metrics: metrics, savedChoice: savedExpansion,
            opensByDefault: opensActivity
        )
        // Collapsed, the stream is proposed no height: it shows its header alone, at the header's own height.
        let streamHeight = open ?? stream.sizeThatFits(ProposedViewSize(width: width, height: 0)).height
        let listHeight = max(min(listIdeal, bounds.height - streamHeight - gap), 0)
        list.place(
            at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: width, height: listHeight)
        )
        stream.place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + listHeight + gap), anchor: .topLeading,
            proposal: ProposedViewSize(width: width, height: streamHeight)
        )
    }

    private var metrics: ActivityRoom.Metrics {
        ActivityRoom.Metrics(
            minimum: Theme.Activity.minimumHeight * scale, maximum: Theme.Activity.maximumHeight * scale,
            gap: Theme.Activity.zoneGap * scale, listFloor: Theme.Activity.listFloor * scale,
            openMinimum: Theme.Activity.openMinimum * scale
        )
    }
}

/// Opaque ground under the panel that covers the sessions, so the rows below do not show through its glass.
private struct DetailOverlayBackdrop: View {
    let scale: CGFloat

    var body: some View {
        Rectangle()
            .fill(Theme.Palette.background)
            .padding(-Theme.Detail.overlayBleed * scale)
            .shadow(
                color: .black.opacity(Theme.Detail.overlayShadowOpacity), radius: Theme.Detail.overlayShadow * scale
            )
    }
}
