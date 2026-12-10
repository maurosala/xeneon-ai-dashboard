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

/// Wide (Xeneon Edge): quotas | sessions | detail at 20/50/30 of the width left after the gaps; compact quota cards.
struct WideLayout: View {
    let zones: ConsoleZones
    let size: CGSize
    let scale: CGFloat

    var body: some View {
        let width = usableWidth(size.width, zones: 3, scale: scale)
        HStack(alignment: .top, spacing: Theme.Size.columnGap * scale) {
            QuotaZone(input: zones.quotas, scale: scale, style: Theme.Quota.compact)
                .frame(width: width * Theme.Zones.wideQuotas)
            SessionsZone(zones: zones, width: width * Theme.Zones.wideSessions, scale: scale, showsSettingsButton: false)
                .frame(width: width * Theme.Zones.wideSessions)
            DetailPanel(zones: zones, scale: scale)
                .frame(width: width * Theme.Zones.wideDetail)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Medium: quotas | sessions; the detail slides over the sessions (a row tap or STATISTICS) and closes with ✕.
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
                SessionsZone(zones: zones, width: sessionsWidth, scale: scale)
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

/// Narrow: one column, the quota cards in a row (or a column when they do not fit) above the sessions; the detail
/// takes the whole height, with "‹ Sessions" to go back.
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
                    SessionsZone(zones: zones, width: size.width, scale: scale)
                }
                .transition(.move(edge: .leading))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .eventAnimation(value: isDetailPresented)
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
