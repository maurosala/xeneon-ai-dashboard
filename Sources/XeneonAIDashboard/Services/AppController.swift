import AppKit
import DashboardCore

/// Wires the app shell: the dashboard window, its mode and full screen, the appearance settings and console
/// preferences, screen changes, the display-awake assertion, the animation gate (whose visibility, sleep and
/// accessibility inputs also drive the `claude agents` poller, the Codex and Antigravity quota pollers and the window
/// appearance), file watching and refreshes, and the request-text socket (`RequestTextListener`).
/// State shown by the menu bar is observable.
@MainActor
@Observable
final class AppController {
    private(set) var windowMode: WindowMode = .window
    private(set) var isEdgeConnected = false
    private(set) var keepsDisplaysAwake = false
    private(set) var isFullScreen = false

    let viewModel = DashboardViewModel()
    let usagePoller: AnthropicUsagePoller
    /// Runs the animations only while the dashboard can be seen and the animations are live.
    let animationGate = AnimationGate()
    /// The Mac's CPU and memory for the top bar, read while the dashboard can be seen.
    let systemLoad = SystemLoadMonitor()
    let requestNotifications = RequestNotifications()
    /// The settings window edits it; changes reach the window and the animations at once.
    let appearance = AppearanceStore()
    /// The settings window edits it; changes reach the dashboard at once.
    let preferences = ConsolePreferencesStore()
    @ObservationIgnored private let agentsPoller: ClaudeAgentsPoller
    @ObservationIgnored private let codexPoller: ProviderQuotaPoller<CodexQuotaService>
    @ObservationIgnored private let antigravityPoller: ProviderQuotaPoller<AntigravityQuotaService>
    @ObservationIgnored private var requestListener: RequestTextListener?
    /// `RequestTextListener.start()` may block (a stale-file probe), so it runs off the main actor.
    @ObservationIgnored private var requestListenerStart: Task<Void, Never>?

    init() {
        let model = viewModel
        usagePoller = AnthropicUsagePoller { [weak model] limits in await model?.applyLimits(limits) ?? false }
        agentsPoller = ClaudeAgentsPoller { [weak model] outcome in await model?.applyClaudeAgents(outcome) }
        codexPoller = ProviderQuotaPoller(service: CodexQuotaService(
            untitledThreads: { [weak model] in await model?.untitledSessionIds(of: .codex) ?? [] },
            heldThreads: { [weak model] in await model?.sessionIds(of: .codex) ?? [] },
            applyThreadNames: { [weak model] names in await model?.applyCodexThreadNames(names) },
            apply: { [weak model] outcome in await model?.applyCodexQuota(outcome) }
        ))
        antigravityPoller = ProviderQuotaPoller(service: AntigravityQuotaService { [weak model] outcome in
            await model?.applyAntigravityQuota(outcome)
        })
    }

    @ObservationIgnored private var placement = WindowPlacement(mode: .window)
    @ObservationIgnored private let wakeAssertion = DisplayWakeAssertion(reason: ShellSettings.wakeAssertionReason)
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var windowController: EdgeWindowController?
    @ObservationIgnored private var fileWatcher: FileWatcher?
    @ObservationIgnored private var screenObserver: NSObjectProtocol?
    @ObservationIgnored private var safetyTask: Task<Void, Never>?
    @ObservationIgnored private var launchedAt = Date()
    @ObservationIgnored private weak var settingsWindow: NSWindow?

    /// Starts everything. Kept out of `init` so `--render-preview` (handled before launch) starts nothing.
    func start() {
        let paths = SourcePaths.resolved()
        viewModel.visibleProviders = preferences.visibleProviders
        viewModel.supervisionEnabled = preferences.supervisionEnabled
        preferences.onChange = { [weak self] in
            self?.viewModel.visibleProviders = $0.visibleProviders
            self?.viewModel.supervisionEnabled = $0.supervisionEnabled
        }
        requestNotifications.onOpen = { [weak self] in self?.showWindow() }
        requestNotifications.start()
        viewModel.onSessionsChanged = { [weak self] sessions in
            guard let self else { return }
            requestNotifications.observe(sessions, visibleProviders: preferences.visibleProviders,
                                         isWindowVisible: animationGate.presence.isWindowVisible)
        }
        viewModel.start(paths: paths, anthropicAPIEnabled: usagePoller.isEnabled)
        startRequestListener(paths)
        usagePoller.onEnabledChange = { [weak self] in self?.viewModel.setAnthropicAPIEnabled($0) }
        viewModel.onClaudeTurnEnded = { [weak self] in self?.usagePoller.requestRefresh() }
        startWatching(paths)
        usagePoller.start()
        setKeepsDisplaysAwake(true)

        animationGate.style = appearance.settings.animation
        animationGate.start()
        let controller = EdgeWindowController(rootView: DashboardScreen(controller: self), animationGate: animationGate)
        controller.onFullScreenChange = { [weak self] in
            self?.isFullScreen = $0
            self?.applySettingsLevel()
        }
        windowController = controller
        applyAppearance(appearance.settings)
        appearance.onChange = { [weak self] in self?.applyAppearance($0) }
        animationGate.onAccessibilityChange = { [weak self] _ in
            guard let self else { return }
            applyAppearance(appearance.settings)
        }
        animationGate.onPresenceChange = { [weak self] in
            self?.agentsPoller.update($0)
            self?.codexPoller.update($0)
            self?.antigravityPoller.update($0)
            self?.systemLoad.update($0)
        }
        agentsPoller.start(presence: animationGate.presence)
        codexPoller.start(presence: animationGate.presence)
        antigravityPoller.start(presence: animationGate.presence)
        systemLoad.start(presence: animationGate.presence)
        launchedAt = Date()
        let edge = DisplayLocator.edgeScreen()
        isEdgeConnected = edge != nil
        place(DisplayRules.initialPlacement(saved: savedWindowMode, isEdgeConnected: isEdgeConnected), edgeScreen: edge)
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
    }

    /// Before the app terminates: shuts both quota services down together and waits for them, so the Codex
    /// app-server's close sequence (stdin, grace, SIGTERM and SIGKILL to its process group) runs and an `agy` read in
    /// flight is killed before the process exits. Bounded by the Codex sequence. Meanwhile the request listener waits
    /// for its start to finish and stops, removing its socket file.
    func prepareToQuit() async {
        async let codex: Void = codexPoller.shutDown()
        async let antigravity: Void = antigravityPoller.shutDown()
        async let requests: Void = stopRequestListener()
        _ = await (codex, antigravity, requests)
    }

    /// Releases the display assertion and stops watching (app termination).
    func stop() {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        safetyTask?.cancel()
        agentsPoller.stop()
        codexPoller.stop()
        antigravityPoller.stop()
        systemLoad.stop()
        requestListener?.stop()
        usagePoller.stop()
        animationGate.stop()
        fileWatcher?.stop()
        viewModel.stop()
        wakeAssertion.release()
        keepsDisplaysAwake = false
    }

    /// The window modes as the menu, the settings and the top bar offer them.
    var windowModeChoice: WindowModeChoice {
        WindowModeChoice(current: windowMode, isEdgeConnected: isEdgeConnected) { [weak self] in self?.select($0) }
    }

    /// What the console's controls do (top bar, quota cards, session rows, detail).
    var consoleActions: ConsoleActions {
        var actions = ConsoleActions(
            showStatistics: { [weak self] in self?.viewModel.showStatistics() },
            showSettings: { [weak self] open in self?.showSettings(open: open) },
            selectLimit: { [weak self] kind in self?.preferences.selectLimit(kind) },
            windowMode: windowModeChoice
        )
        actions.pinSession = { [weak self] id in self?.viewModel.pin(id) }
        actions.followAutomatically = { [weak self] in self?.viewModel.followAutomatically() }
        actions.showMostUrgent = { [weak self] in self?.viewModel.showMostUrgent() }
        return actions
    }

    /// Chosen from the menu, the settings or the top bar: saved as the preference. The Edge needs its screen.
    func select(_ mode: WindowMode) {
        let edge = DisplayLocator.edgeScreen()
        guard DisplayRules.isSelectable(mode, isEdgeConnected: edge != nil) else { return }
        defaults.set(mode.rawValue, forKey: ShellSettings.windowModeKey)
        place(WindowPlacement(mode: mode), edgeScreen: edge)
    }

    func showWindow() {
        windowController?.show()
    }

    /// "Impostazioni…": `open` shows the settings window (SwiftUI `openSettings`, the `Settings` scene); this puts it
    /// in front of other apps. A menu-bar app is not active, and macOS may refuse to activate it, so the window is
    /// also ordered front on its own: here when it already exists, from `settingsWindowAppeared` when `open` has
    /// just created it. Edge and Floating need Settings at a higher window level than the dashboard.
    func showSettings(open: () -> Void) {
        NSApp.activate()
        open()
        Task { @MainActor [weak self] in
            self?.bringSettingsToFront()
        }
    }

    /// From `SettingsView` (`WindowAccessor`): its window, each time the view joins one.
    func settingsWindowAppeared(_ window: NSWindow) {
        settingsWindow = window
        bringSettingsToFront()
    }

    /// "Tutto schermo": Standard or Floating only.
    func toggleFullScreen() {
        guard DisplayRules.allowsFullScreen(windowMode) else { return }
        windowController?.toggleFullScreen()
    }

    func setKeepsDisplaysAwake(_ isOn: Bool) {
        wakeAssertion.isEnabled = isOn
        keepsDisplaysAwake = wakeAssertion.isEnabled
    }

    func refreshNow() {
        viewModel.requestRefresh()
        agentsPoller.requestRefresh()
        codexPoller.requestRefresh()
        antigravityPoller.requestRefresh()
        usagePoller.requestRefresh()
    }

    // MARK: Private

    private func bringSettingsToFront() {
        guard let settingsWindow else { return }
        applySettingsLevel()
        settingsWindow.makeKeyAndOrderFront(nil)
        settingsWindow.orderFrontRegardless()
    }

    private func applySettingsLevel() {
        settingsWindow?.level = ShellSettings.settingsWindowLevel(mode: windowMode, isFullScreen: isFullScreen)
    }

    /// The window shows the settings adapted to "Riduci trasparenza"; the stored settings never change.
    private func applyAppearance(_ settings: AppearanceSettings) {
        animationGate.style = settings.animation
        windowController?.applyAppearance(
            settings.adapted(reduceTransparency: animationGate.accessibility.reduceTransparency)
        )
    }

    private var savedWindowMode: WindowMode? {
        defaults.string(forKey: ShellSettings.windowModeKey).flatMap(WindowMode.init(rawValue:))
    }

    /// `activates`: bring the app to the front (launch, menu choice). Screen changes never do: they would steal
    /// focus from whatever the user is typing in.
    private func place(_ newPlacement: WindowPlacement, edgeScreen: NSScreen?, activates: Bool = true) {
        placement = newPlacement
        windowMode = newPlacement.mode
        let settingsWereKey = settingsWindow?.isKeyWindow == true
        windowController?.apply(newPlacement.mode, edgeScreen: edgeScreen, activates: activates && !settingsWereKey)
        applySettingsLevel()
        if settingsWereKey { settingsWindow?.orderFrontRegardless() }
    }

    /// Edge vanished while on it → window (preference unchanged); back → Edge. A chosen window never moves;
    /// a window waiting for the Edge since launch moves within the launch grace period (Ruling R13). A Standard or
    /// Floating window left on a disconnected display comes back to the main screen.
    private func screensChanged() {
        let edge = DisplayLocator.edgeScreen()
        isEdgeConnected = edge != nil
        let next = DisplayRules.placementAfterScreenChange(
            placement, isEdgeConnected: isEdgeConnected, timeSinceLaunch: Date().timeIntervalSince(launchedAt)
        )
        // On the Edge, re-apply even when unchanged: its frame may have moved. A placement also brings a Standard or
        // Floating window back on-screen; without one, check it here.
        if next != placement || next.mode == .edge {
            place(next, edgeScreen: edge, activates: false)
        } else {
            windowController?.moveOnScreenIfNeeded()
        }
    }

    /// The relay's request texts (`<dataDir>/requests.sock`), folded into the state in memory only. The data dir is
    /// made owner-only first: the socket's privacy relies on it. A failure (another instance listening, a path too long,
    /// a POSIX call) is logged as its case alone and the app runs on without texts: the detail falls back to the tool
    /// or "The content is available in the source app". A text delivered while the listener stops is still folded.
    private func startRequestListener(_ paths: SourcePaths) {
        let model = viewModel
        let listener = RequestTextListener(socket: paths.requestSocket) { [weak model] text in
            Task { await model?.applyRequestText(text) }
        }
        requestListener = listener
        let dataDir = paths.dataDir
        requestListenerStart = Task.detached {
            do throws(RequestTextSocketError) {
                try RequestSocketDirectory.makeOwnerOnly(dataDir)
                try listener.start()
            } catch {
                FileHandle.standardError.write(Data("\(error)\n".utf8))
            }
        }
    }

    /// Waits for a start still binding (so it cannot leave a socket behind), then stops: the socket file goes.
    private func stopRequestListener() async {
        await requestListenerStart?.value
        requestListener?.stop()
    }

    private func startWatching(_ paths: SourcePaths) {
        let watcher = FileWatcher(
            roots: [paths.claudeProjects, paths.codexSessions, paths.dataDir],
            filter: SourceChangeFilter(paths: paths),
            debounce: AppConstants.ingestDebounce
        ) { [weak self] scope in
            self?.viewModel.requestRefresh(scope)
        }
        watcher.start()
        fileWatcher = watcher
        safetyTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(ShellSettings.safetyRefreshInterval))
                self?.fileWatcher?.restartIfRootsChanged()
                self?.viewModel.requestRefresh()
            }
        }
    }
}
