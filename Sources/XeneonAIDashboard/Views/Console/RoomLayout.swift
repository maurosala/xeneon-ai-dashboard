import SwiftUI
import DashboardCore

struct RoomLayout: View {
    let zones: ConsoleZones
    let size: CGSize
    let mode: LayoutMode
    let scale: CGFloat
    @Binding var detailPresented: Bool
    let inactiveMinutes: Int

    var body: some View {
        let gap = Theme.Size.columnGap * scale
        let width = mode == .wide ? (size.width - 2 * gap) * Theme.Zones.wideQuotas :
            max((size.width - gap) * Theme.Zones.mediumQuotas, 224)
        HStack(spacing: gap) {
            QuotaZone(input: zones.quotas, scale: scale).frame(width: width)
            RoomStage(sessions: zones.state.sessions, filter: zones.quotas.filter.current,
                      now: zones.now, minutes: inactiveMinutes,
                      visible: zones.quotas.preferences.visibleProviders, scale: scale,
                      select: zones.actions.pinSession)
            .overlay(alignment: .topLeading) {
                if let filter = zones.quotas.filter.current {
                    Button { zones.quotas.filter.toggle(filter) } label: {
                        Text(Copy.onlyProvider(filter) + " ×").lineLimit(1)
                    }
                    .buttonStyle(.console)
                    .padding(8 * scale)
                    .accessibilityHint(Copy.showAllSessionsHint)
                }
            }
            .overlay(alignment: .trailing) {
                if detailPresented && zones.detail != .statistics {
                    DetailPanel(zones: zones, dismissal: .close {
                        zones.actions.followAutomatically()
                        detailPresented = false
                    }, scale: scale)
                    .frame(maxWidth: 720 * scale)
                    .background(Theme.Palette.background)
                }
            }
        }
    }
}
