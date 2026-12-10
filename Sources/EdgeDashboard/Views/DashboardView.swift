import SwiftUI
import DashboardCore

/// The whole dashboard: the HUD background, the top bar, the layout picked from the available size (spec §5) and,
/// along the bottom, the telemetry ticker (not in the narrow layout) and the status note. Presentation only; the
/// ring, the pulse and the ticker move on Core Animation layers (`MotionLayer`). Whether the medium / narrow detail
/// is open is view state: a row tap or STATISTICHE opens it, ✕ or "‹ Sessioni" closes it (the selection itself lives
/// in `DashboardViewModel`).
struct DashboardView: View {
    /// Already projected on `preferences.visibleProviders` (`VisibleProjection`).
    let state: DashboardState
    /// Providers shown (the ticker names only these) and the window each quota card shows.
    let preferences: ConsolePreferences
    let now: Date
    let macName: String
    var actions = ConsoleActions.inert
    /// Resolved by `DetailSelection` on `state`.
    var detail = DetailContent.statistics
    var detailMode = DetailMode.follow
    /// Last read of the Anthropic limits, for the ticker; `nil` leaves its segment out.
    var anthropicUpdatedAt: Date?
    var isImporting = false
    /// Opacity of the HUD base fill (below 1 with the translucent background); grid, scan and content stay full.
    var baseFillOpacity = AppearanceSettings.standard.effectiveBaseFillOpacity
    /// The medium / narrow detail starts open (snapshots).
    var presentsDetail = false

    /// `nil` until the user opens or closes the detail.
    @State private var detailPresentation: Bool?

    var body: some View {
        GeometryReader { proxy in
            let metrics = LayoutMetrics.make(for: proxy.size)
            let padding = metrics.scaled(Theme.Size.padding)
            let width = max(proxy.size.width - 2 * padding, 0)
            let barHeight = metrics.scaled(Theme.TopBar.height + Theme.TopBar.gap)
            let zonesSize = CGSize(width: width, height: max(proxy.size.height - 2 * padding - barHeight, 0))
            let zones = consoleZones(mode: metrics.mode)
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: metrics.scaled(Theme.TopBar.gap)) {
                    TopBar(state: state, now: now, macName: macName, actions: zones.actions,
                           isStatisticsActive: isStatisticsShown(mode: metrics.mode))
                        .frame(height: metrics.scaled(Theme.TopBar.height))
                    layout(zones, mode: metrics.mode, size: zonesSize, scale: metrics.scale)
                        .frame(width: zonesSize.width, height: zonesSize.height, alignment: .topLeading)
                }
                .environment(\.hudScale, metrics.scale)
                .padding(padding)
                footer(metrics: metrics, size: proxy.size, padding: padding)
            }
        }
        .background { background }
    }

    /// Also under the titlebar of the window mode, which the layout keeps out of.
    private var background: some View {
        GeometryReader { proxy in
            HUDBackground(
                size: proxy.size, scale: LayoutMetrics.make(for: proxy.size).scale, baseFillOpacity: baseFillOpacity
            )
        }
        .ignoresSafeArea()
    }

    private var isDetailPresented: Binding<Bool> {
        Binding(get: { detailPresentation ?? presentsDetail }, set: { detailPresentation = $0 })
    }

    /// The statistics are on screen: pinned, and outside the wide layout also with the detail open.
    private func isStatisticsShown(mode: LayoutMode) -> Bool {
        detailMode == .statistics && (mode == .wide || isDetailPresented.wrappedValue)
    }

    /// Outside the wide layout, a row tap and STATISTICHE also open the detail; a second STATISTICHE closes it.
    private func consoleZones(mode: LayoutMode) -> ConsoleZones {
        let opening = mode == .wide ? actions : actions.opening { isDetailPresented.wrappedValue = true }
        let opened = opening.togglingStatistics(isActive: isStatisticsShown(mode: mode)) {
            if mode != .wide { isDetailPresented.wrappedValue = false }
        }
        return ConsoleZones(
            state: state, groups: SessionGroups.make(state.sessions),
            quotas: QuotaZoneInput(state: state, preferences: preferences, now: now, onSelectLimit: actions.selectLimit),
            detail: detail, detailMode: detailMode, hasNoProviders: preferences.visibleProviders.isEmpty, now: now,
            actions: opened
        )
    }

    @ViewBuilder
    private func layout(_ zones: ConsoleZones, mode: LayoutMode, size: CGSize, scale: CGFloat) -> some View {
        switch mode {
        case .wide: WideLayout(zones: zones, size: size, scale: scale)
        case .medium: MediumLayout(zones: zones, size: size, scale: scale, isDetailPresented: isDetailPresented)
        case .narrow: NarrowLayout(zones: zones, size: size, scale: scale, isDetailPresented: isDetailPresented)
        }
    }

    /// Inside the bottom padding: the ticker takes the width the status note leaves.
    private func footer(metrics: LayoutMetrics, size: CGSize, padding: CGFloat) -> some View {
        let scale = metrics.scale
        let hasStatus = isImporting || state.ingestionError != nil
        return HStack(alignment: .bottom, spacing: Theme.Size.columnGap * scale) {
            if metrics.mode != .narrow {
                TelemetryTicker(
                    text: TelemetryLine.text(
                        state: state,
                        visible: preferences.visibleProviders, anthropicUpdatedAt: anthropicUpdatedAt, now: now
                    ),
                    scale: scale
                )
            }
            if hasStatus {
                StatusNote(isImporting: isImporting, error: state.ingestionError, scale: scale)
                    .frame(maxWidth: size.width * Theme.Proportion.statusNoteMaxWidth, alignment: .trailing)
            }
        }
        .padding(.horizontal, padding)
        .padding(.bottom, Theme.Size.footerInset * scale)
        .frame(width: size.width, height: size.height, alignment: .bottomTrailing)
    }
}
