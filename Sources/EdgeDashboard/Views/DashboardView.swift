import SwiftUI
import DashboardCore

/// The whole dashboard: the HUD background, the top bar, the layout picked from the available size (spec §5) and,
/// along the bottom, the telemetry ticker (not in the narrow layout) and the status note. Presentation only; the
/// ring, the pulse and the ticker move on Core Animation layers (`MotionLayer`). Whether the medium / narrow detail
/// is open is view state: a row tap or STATISTICS opens it, ✕ or "‹ Sessions" closes it and returns to following
/// (the selection itself lives in `DashboardViewModel`). So is the session list's provider filter, set by a quota card tap and never saved: it
/// filters the rows and their header counts only, while the top bar, the ticker and the detail stay on every session.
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
    /// The user's last choice of what to see (`DashboardViewModel.attention`); `nil`: no request is unseen.
    var attention: RequestAttention?
    /// Last read of the Anthropic limits, for the ticker; `nil` leaves its segment out.
    var anthropicUpdatedAt: Date?
    var isImporting = false
    /// Opacity of the HUD base fill (below 1 with the translucent background); grid, scan and content stay full.
    var baseFillOpacity = AppearanceSettings.standard.effectiveBaseFillOpacity
    /// The medium / narrow detail starts open (snapshots).
    var presentsDetail = false
    /// The session list starts filtered to this provider (snapshots).
    var presentsFilter: Provider?

    /// `nil` until the user opens or closes the detail.
    @State private var detailPresentation: Bool?
    /// `nil` until the user taps a quota card or the "ONLY …" tag; then the filter chosen (`.some(nil)`: none).
    @State private var filterSelection: Provider??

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
                           isStatisticsActive: isStatisticsShown(mode: metrics.mode),
                           hasUnseenRequests: !zones.unseen.isEmpty)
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
        // Hiding the filtered provider in Settings clears the filter: showing it again does not bring it back.
        .onChange(of: preferences.visibleProviders) {
            if sessionFilter == nil, (filterSelection ?? presentsFilter) != nil { filterSelection = .some(nil) }
        }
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

    /// The provider filter in force: none for a provider hidden in Settings (`SessionProviderFilter.effective`).
    private var sessionFilter: Provider? {
        SessionProviderFilter.effective(filterSelection ?? presentsFilter, visible: preferences.visibleProviders)
    }

    private var filterChoice: ProviderFilterChoice {
        ProviderFilterChoice(current: sessionFilter) { provider in
            filterSelection = .some(SessionProviderFilter.toggled(sessionFilter, tapping: provider))
        }
    }

    /// The detail is on screen: always in the wide layout, outside it only while open.
    private func isDetailShown(mode: LayoutMode) -> Bool {
        mode == .wide || isDetailPresented.wrappedValue
    }

    /// The statistics are on screen: pinned, and outside the wide layout also with the detail open.
    private func isStatisticsShown(mode: LayoutMode) -> Bool {
        detailMode == .statistics && isDetailShown(mode: mode)
    }

    /// The requests the user has not seen, flagged only in MANUAL or with the detail off screen
    /// (`RequestAttention.isActive`). A session counts as seen only while the detail shows it on screen, so with the
    /// medium / narrow detail closed every request that arrived since the last choice stays unseen.
    private func unseenRequests(mode: LayoutMode) -> Set<SessionSnapshot.ID> {
        let isDetailVisible = isDetailShown(mode: mode)
        guard let attention, RequestAttention.isActive(mode: detailMode, isDetailVisible: isDetailVisible) else {
            return []
        }
        let onScreen: SessionSnapshot.ID? = if isDetailVisible, case .session(let session) = detail {
            session.id
        } else {
            nil
        }
        return attention.unseen(in: state.sessions, shown: onScreen, now: now)
    }

    /// Outside the wide layout, a row tap and STATISTICS also open the detail; a second STATISTICS closes it. With
    /// the detail on screen, a second tap on the pinned row goes back to following.
    private func consoleZones(mode: LayoutMode) -> ConsoleZones {
        let opening = mode == .wide ? actions : actions.opening { isDetailPresented.wrappedValue = true }
        let opened = opening.togglingStatistics(isActive: isStatisticsShown(mode: mode)) {
            if mode != .wide { isDetailPresented.wrappedValue = false }
        }
        .togglingPin(current: detailMode, isDetailShown: isDetailShown(mode: mode))
        return ConsoleZones(
            state: state, groups: SessionGroups.make(SessionProviderFilter.sessions(state.sessions, filter: sessionFilter), now: now),
            quotas: QuotaZoneInput(
                state: state, preferences: preferences, now: now, onSelectLimit: actions.selectLimit, filter: filterChoice
            ),
            detail: detail, detailMode: detailMode, hasNoProviders: preferences.visibleProviders.isEmpty, now: now,
            actions: opened, unseen: unseenRequests(mode: mode)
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
                    text: ActivityLine.ticker(
                        events: state.activity, state: state, now: now, calendar: .autoupdatingCurrent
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
