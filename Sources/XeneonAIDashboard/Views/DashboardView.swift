import SwiftUI
import DashboardCore

/// The whole dashboard: the grid background, the top bar edge to edge, the layout picked from the available size
/// (spec §5) and, along the bottom edge to edge, the ticker bar (`TickerBar`: recent events, not in the narrow layout,
/// the status note and the sync indicator). Presentation only; the pulse and the ticker move on Core Animation layers
/// (`MotionLayer`).
/// Whether the medium / narrow detail is open is view state: a row tap or STATISTICS opens it, ✕ or "‹ Sessions"
/// closes it and returns to following (the selection itself lives in `DashboardViewModel`). So is the session list's
/// provider filter, set by a quota card tap and never saved: it filters the rows and their header counts only, while
/// the top bar, the ticker, the Activity Stream and the detail stay on every session.
struct DashboardView: View {
    /// Already projected on `preferences.visibleProviders` (`VisibleProjection`).
    let state: DashboardState
    /// Providers shown and the window each quota card shows.
    let preferences: ConsolePreferences
    let now: Date
    let macName: String
    var actions = ConsoleActions.inert
    /// Resolved by `DetailSelection` on `state`.
    var detail = DetailContent.statistics
    var detailMode = DetailMode.follow
    /// The requests on screen at the user's last choice (`DashboardViewModel.attention`); `nil`: no request is unseen.
    var attention: RequestAttention?
    var isImporting = false
    /// Opacity of the base fill (below 1 with the translucent background); grid and content stay full.
    var baseFillOpacity = AppearanceSettings.standard.effectiveBaseFillOpacity
    /// The medium / narrow detail starts open (snapshots).
    var presentsDetail = false
    /// The session list starts filtered to this provider (snapshots).
    var presentsFilter: Provider?
    var room: Binding<Bool> = .constant(false)
    @AppStorage("room.inactiveMinutes") private var inactiveMinutes = 30

    /// `nil` until the user opens or closes the detail.
    @State private var detailPresentation: Bool?
    /// `nil` until the user taps a quota card or the "ONLY …" tag; then the filter chosen (`.some(nil)`: none).
    @State private var filterSelection: Provider??

    var body: some View {
        GeometryReader { proxy in
            let metrics = LayoutMetrics.make(for: proxy.size)
            let padding = metrics.scaled(Theme.Size.padding)
            let width = max(proxy.size.width - 2 * padding, 0)
            let chrome = metrics.scaled(
                Theme.TopBar.height + Theme.TopBar.gap + Theme.Size.footerGap + Theme.Size.tickerBarHeight
            )
            let zonesSize = CGSize(width: width, height: max(proxy.size.height - chrome, 0))
            let zones = consoleZones(mode: metrics.mode)
            VStack(spacing: 0) {
                TopBar(groups: zones.allGroups, macName: macName, actions: zones.actions,
                       inactiveMinutes: $inactiveMinutes,
                       isStatisticsActive: isStatisticsShown(mode: metrics.mode),
                       hasUnseenRequests: !zones.unseen.isEmpty, room: room.wrappedValue, toggleRoom: {
                           isDetailPresented.wrappedValue = false
                           if detailMode != .follow { actions.followAutomatically() }
                           room.wrappedValue.toggle()
                       })
                    .padding(.horizontal, padding)
                    .frame(height: metrics.scaled(Theme.TopBar.height))
                    .consoleBar(divider: .bottom, opacity: Theme.Component.topBarOpacity, scale: metrics.scale)
                layout(zones, mode: metrics.mode, size: zonesSize, scale: metrics.scale)
                    .frame(width: zonesSize.width, height: zonesSize.height, alignment: .topLeading)
                    .padding(.top, metrics.scaled(Theme.TopBar.gap))
                    .padding(.bottom, metrics.scaled(Theme.Size.footerGap))
                TickerBar(
                    state: state, readyCount: zones.allGroups.ready.count, now: now, showsTicker: metrics.mode != .narrow, isImporting: isImporting,
                    statusMaxWidth: proxy.size.width * Theme.Proportion.statusNoteMaxWidth, scale: metrics.scale
                )
                .padding(.horizontal, padding)
                .frame(height: metrics.scaled(Theme.Size.tickerBarHeight))
                .consoleBar(divider: .top, opacity: Theme.Component.tickerBarOpacity, scale: metrics.scale)
            }
            .environment(\.consoleScale, metrics.scale)
            .environment(\.windowContentHeight, proxy.size.height)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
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
            GridBackground(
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
        (mode == .wide && !room.wrappedValue) || isDetailPresented.wrappedValue
    }

    /// The statistics are on screen: pinned, and outside the wide layout also with the detail open.
    private func isStatisticsShown(mode: LayoutMode) -> Bool {
        !room.wrappedValue && detailMode == .statistics && isDetailShown(mode: mode)
    }

    /// The requests the user has not seen, flagged only in MANUAL or with the detail off screen
    /// (`RequestAttention.isActive`). A session counts as seen only while the detail shows it on screen, so with the
    /// medium / narrow detail closed every request not on screen at the last choice stays unseen.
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
    func consoleZones(mode: LayoutMode) -> ConsoleZones {
        let opening = mode == .wide && !room.wrappedValue ? actions : actions.opening { isDetailPresented.wrappedValue = true }
        var opened = opening.togglingStatistics(isActive: isStatisticsShown(mode: mode)) {
            if mode != .wide { isDetailPresented.wrappedValue = false }
        }
        .togglingPin(current: detailMode, isDetailShown: isDetailShown(mode: mode))
        if room.wrappedValue { opened.showStatistics = {} }
        let window = TimeInterval(inactiveMinutes) * 60
        let allGroups = SessionGroups.make(state.sessions, now: now, visibilityWindow: window)
        let groups = sessionFilter == nil ? allGroups : SessionGroups.make(
            SessionProviderFilter.sessions(state.sessions, filter: sessionFilter), now: now, visibilityWindow: window
        )
        return ConsoleZones(
            state: state, groups: groups, allGroups: allGroups,
            quotas: QuotaZoneInput(
                state: state, preferences: preferences, now: now, onSelectLimit: actions.selectLimit, filter: filterChoice
            ),
            detail: detail, detailMode: detailMode, hasNoProviders: preferences.visibleProviders.isEmpty, now: now,
            actions: opened, unseen: unseenRequests(mode: mode)
        )
    }

    @ViewBuilder
    private func layout(_ zones: ConsoleZones, mode: LayoutMode, size: CGSize, scale: CGFloat) -> some View {
        if room.wrappedValue {
            RoomLayout(zones: zones, size: size, mode: mode, scale: scale, detailPresented: isDetailPresented,
                       inactiveMinutes: inactiveMinutes)
        } else {
            standardLayout(zones, mode: mode, size: size, scale: scale)
        }
    }

    @ViewBuilder
    private func standardLayout(_ zones: ConsoleZones, mode: LayoutMode, size: CGSize, scale: CGFloat) -> some View {
        switch mode {
        case .wide: WideLayout(zones: zones, size: size, scale: scale)
        case .medium: MediumLayout(zones: zones, size: size, scale: scale, isDetailPresented: isDetailPresented)
        case .narrow: NarrowLayout(zones: zones, size: size, scale: scale, isDetailPresented: isDetailPresented)
        }
    }
}
