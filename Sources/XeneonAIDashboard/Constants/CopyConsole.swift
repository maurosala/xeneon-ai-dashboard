import Foundation
import DashboardCore

/// The console's words (English UI): top bar, quota cards, sessions zone and detail panel. Split from `Copy` like
/// `ThemeConsole` from `Theme`.
extension Copy {
    // Console top bar
    static let statistics = "Statistics"
    /// The Mac's load before STATISTICS (`SystemLoadReadout`).
    static func cpuLoad(_ percent: Int) -> String { "CPU \(percent)%" }
    static func memoryLoad(_ percent: Int) -> String { "MEM \(percent)%" }
    static let loadSeparator = "·"
    /// Top bar, when the computer name cannot be read.
    static let unknownMac = "Mac"
    /// Accessibility label of the ⚙ button.
    static let settingsButton = "Settings"
    /// Between the names of the providers with degraded data: "● STALE · CLAUDE · CODEX".
    static let providerListSeparator = " · "
    /// Before the ticker's sync indicator.
    static let syncMarker = "●"
    /// The ticker's sync indicator while no visible provider's data is degraded ("● SYNCED").
    static let synced = "\(syncMarker) Synced"
    /// The sync indicator naming the providers with degraded data (`StaleDataIndicator`): "● STALE · CLAUDE · CODEX".
    static func syncStale(_ providers: [Provider]) -> String {
        (["\(syncMarker) Stale"] + providers.map(providerName)).joined(separator: providerListSeparator)
    }
    /// VoiceOver label of the sync indicator, without the marker.
    static let syncedLabel = "Synced"
    /// VoiceOver label of the sync indicator with degraded data: "Stale data: Claude, Codex".
    static func syncStaleLabel(_ providers: [Provider]) -> String {
        "Stale data: \(providers.map(providerName).joined(separator: accessibilityListSeparator))"
    }

    // Quota cards
    /// The quota zone's title ("ACCOUNT QUOTA"): the cards are the accounts' quotas, not this Mac's use (design §7).
    static let quotaZoneTitle = "Account quota"
    /// The cards show what is left of each window, explicitly labelled.
    static let remaining = "Remaining"
    /// A window without data: "—" where the value goes, "Not available" where the reset goes.
    static let missingValue = "—"
    static let notAvailable = "Not available"
    /// A window the plan does not have (a Codex plan with a weekly limit only).
    static let noLimitOnPlan = "No limit on this plan"
    /// A window whose reset has passed: no percentage until a new reading arrives.
    static let awaitingUpdate = "awaiting update"
    /// A window that has not started (Antigravity sends a reset at the Unix epoch): where the reset goes.
    static let notYetUsed = "not yet used"
    static let divergentSources = "sources disagree"
    /// Status line of a provider with no reading at all.
    static let noReading = "no reading"
    /// Accessibility hint of the ⇄ of the ACCOUNT QUOTA heading (its label is the other window's, "7d").
    static let switchWindowHint = "Shows this window in every card's ring"
    /// Accessibility hint of a card while its provider filters the session list.
    static let showAllSessionsHint = "Shows all sessions"
    /// Accessibility hint of a card: tapping it filters the session list to its provider.
    static func showOnlySessionsHint(_ provider: Provider) -> String {
        "Shows only the \(providerName(provider)) sessions"
    }

    static func windowLabel(_ kind: LimitWindowKind) -> String {
        switch kind {
        case .fiveHour: "5h"
        case .weekly: "7d"
        }
    }

    /// The card of a provider that cannot be read yet (`IntegrationStatus.needsSetup`).
    static func needsSetup(_ provider: Provider) -> String {
        switch provider {
        case .claude: "Needs setup: install the claude CLI"
        case .codex: "Needs setup: install the codex CLI"
        case .antigravity: "Needs setup: install the agy CLI"
        }
    }

    /// The line of a card whose provider gives no reading (`QuotaCardStatus`, Global Constraints). Antigravity names
    /// its CLI: its quotas come only from `agy`.
    static func quotaStatus(_ status: QuotaCardStatus, provider: Provider) -> String {
        switch (status, provider) {
        case (.needsSetup, _): needsSetup(provider)
        case (.notInstalled, .antigravity): "agy CLI not found"
        case (.notInstalled, _): "\(providerName(provider)) not found"
        case (.loginRequired, _): "Log in to \(providerName(provider)) to read the quotas"
        case (.unsupportedVersion, .antigravity): "Update agy to \(AntigravityCLIKeys.minimumVersion) or later"
        case (.unsupportedVersion, _): "\(providerName(provider)) version not supported"
        case (.quotaNotApplicable, _): "API account: no subscription quota"
        }
    }

    static let integrationsSection = "Integrations"
    static let lastHook = "Last hook"
    static let lastIntegrationCheck = "Last CLI check"
    static let selectedQuotaReading = "Selected quota reading"
    static let noReadingYet = "None observed yet"
    static let checkingIntegration = "Waiting for first check"
    static let requestNotifications = "Notify me of new requests when the dashboard is hidden"
    static let notificationsPermission = "Allow notifications for Xeneon AI Dashboard in System Settings → Notifications."

    static func requestNotificationTitle(_ provider: Provider) -> String {
        "\(providerName(provider)) needs you"
    }

    static func integrationCheck(_ status: IntegrationStatus?, provider: Provider) -> String {
        switch status {
        case nil: checkingIntegration
        case .ready: "CLI found"
        case .notInstalled, .needsSetup: needsSetup(provider)
        case .loginRequired: quotaStatus(.loginRequired, provider: provider)
        case .unsupportedVersion: quotaStatus(.unsupportedVersion, provider: provider)
        case .quotaNotApplicable: quotaStatus(.quotaNotApplicable, provider: provider)
        case .transientError: "CLI found. Last check failed."
        case .disabled: "Disabled"
        }
    }

    static func verifyHooks(_ provider: Provider) -> String {
        let command = "xeneon-ai-dashboard-hook setup --only \(provider.rawValue)"
        if provider == .codex { return "Run \(command), approve the hooks with /hooks in Codex, then start a session." }
        return "Run \(command), then start a new session."
    }

    static func waitingCount(_ count: Int) -> String { "\(count) waiting" }
    static func workingCount(_ count: Int) -> String { "\(count) working" }
    static func readyCount(_ count: Int) -> String { "\(count) ready" }
    /// The top bar's requests: "1 NEEDS YOU".
    static func needsYouCount(_ count: Int) -> String { "\(count) needs you" }
    /// Accessibility value of the outlined NEEDS YOU count and of the amber SHOW MOST URGENT.
    static let newRequestsWaiting = "New requests waiting"

    // Sessions zone
    static let sessionsZoneTitle = "Sessions on this Mac"
    static let noSessions = "No sessions"
    /// The list filtered to a provider that has no session: "No Codex sessions".
    static func noProviderSessions(_ provider: Provider) -> String { "No \(providerName(provider)) sessions" }
    /// The sessions header's tag while a quota card filters the list: "ONLY CLAUDE" (a tap clears it).
    static func onlyProvider(_ provider: Provider) -> String { "Only \(providerName(provider))" }
    static let processEnded = "process ended"
    /// Accessibility hint of the pinned row: a second tap returns the detail to following (wide layout).
    static let unpinRowHint = "Tap again to show the most urgent session"
    /// Tag of a Claude row whose Bash command still runs in the background while the session waits or is done.
    static let backgroundCommand = "background task"
    /// Tag of a row whose source stopped answering (its state is the last one read).
    static let staleSession = "stale data"
    /// Disclosure marks of the collapsible groups ("Inactive and ended", "Recent activity"): collapsed, expanded.
    static let groupCollapsed = "▸"
    static let groupExpanded = "▾"
    static func disclosure(isExpanded: Bool) -> String { isExpanded ? groupExpanded : groupCollapsed }
    /// Accessibility value of those headers and of TECHNICAL, read instead of the marks.
    static let collapsedValue = "Collapsed"
    static let expandedValue = "Expanded"
    static func disclosureValue(isExpanded: Bool) -> String { isExpanded ? expandedValue : collapsedValue }
    /// The group of the sessions that failed in the selected error window, under the requests.
    static let errorsGroup = "Errors"
    /// Tag of a request that arrived after the user last chose what to see ("NEW").
    static let newRequestTag = "New"
    /// Accessibility value of that row (the marker itself is not read).
    static let followedRow = "Shown by supervision"

    static func inactiveGroup(_ count: Int) -> String { "Inactive and ended (\(count))" }

    // Activity Stream (under the session list, and in the detail)
    /// Its section label, uppercased by the view ("RECENT ACTIVITY").
    static let recentActivity = "Recent activity"
    static let noActivity = "No activity yet"
    /// Accessibility hint of a stream row whose session still exists: a tap pins it in the detail.
    static let showSessionHint = "Shows this session"

    /// The state of a session, always written out (Global Constraints).
    static func sessionState(_ kind: SessionStatusKind) -> String {
        switch kind {
        case .working: "Working"
        case .awaitingAnswer: "Waiting for answer"
        case .awaitingApproval: "Waiting for approval"
        case .ready: "Answer ready"
        case .idle: "Idle"
        case .failed: "Error"
        case .unknown: "Not updated"
        }
    }

    /// "6m"; "at least 6m" when the wait was already under way when first seen (the time is a lower bound).
    static func timeInState(_ time: TimeInState) -> String {
        switch time {
        case .inState(let elapsed): elapsed
        case .observedWaiting(let elapsed): "at least \(elapsed)"
        }
    }

    /// Counts in the zone header and beside the inactive group (Ruling R3).
    static func sessionCount(_ count: SessionCount) -> String {
        let value = count.value
        return switch count.kind {
        case .waiting: waitingCount(value)
        case .ready: readyCount(value)
        case .idle: "\(value) idle"
        case .working: workingCount(value)
        case .failed: value == 1 ? "1 error" : "\(value) errors"
        case .unknown: "\(value) not updated"
        }
    }

    // Detail panel
    static let detailTitle = "Detail"
    /// The AUTO indicator of the detail header: "AUTO · SUPERVISING".
    static let autoSupervising = "Auto · Supervising"
    /// The MANUAL button of the detail header: "SHOW MOST URGENT".
    static let showMostUrgent = "Show most urgent"
    /// The overview's title (uppercased by `SectionLabel`: "SYSTEM OPERATIONAL").
    static let systemOperational = "System operational"
    /// The overview's title while a request or a recent error waits, in amber ("ATTENTION REQUIRED").
    static let attentionRequired = "Attention required"
    /// The overview's sources line when no integration has a problem.
    static let allSourcesConnected = "All sources connected"
    static let factSources = "Sources"
    /// Today's tokens of every session on this Mac, in the statistics and the overview (design §7): not a quota.
    static let thisMacToday = "This Mac today"
    static let closeDetail = "Close"
    /// Back from the full-height detail of the single-column layout.
    static let backToSessions = "Sessions"
    /// Before a request's state in the detail: "NEEDS YOU · WAITING FOR APPROVAL".
    static let needsYou = "Needs you"
    /// The detail's collapsible section with the process, the folder and the liveness ("TECHNICAL ▸").
    static let technical = "Technical"
    /// A request whose text or command the source did not give.
    static let contentInSourceApp = "The content is available in the source app"
    static let noProviders = "No provider selected"
    static let openSettings = "Open Settings"
    static let factReason = "Reason"
    /// The tool a permission request is about.
    static let factTool = "Tool"
    // Request text (Claude hooks, memory only)
    static let factQuestion = "Question"
    static let factOptions = "Options"
    static let multipleAnswers = "Multiple answers allowed"
    static let factPlan = "Proposed plan"
    /// The summary of a `Bash` permission (its command line).
    static let factCommand = "Command"
    /// The summary of any other tool's permission (a file, a path, an address…).
    static let factRequest = "Request"
    static let factMessage = "Message"
    static let factError = "Error"
    static let factLastAction = "Last operation"
    /// This session's tokens of today (`DashboardState.sessionTokensToday`), shown only when it has some.
    static let factSessionTokens = "Session tokens today"
    /// When a ready answer arrived ("14:58").
    static let factCompleted = "Completed"
    /// When a session failed ("14:47").
    static let factFailed = "Failed"
    static let factLiveness = "Liveness"
    static let factFolder = "Folder"
    static let factProcess = "Process"
    static let factName = "Name"

    /// The state line of a request in the detail: "Needs you · Waiting for approval".
    static func detailRequestState(_ kind: SessionStatusKind) -> String {
        "\(needsYou)\(separator)\(sessionState(kind))"
    }

    /// The overview's count of the sessions in "Inactive and ended", the number its header shows: "3 inactive".
    static func inactiveCount(_ count: Int) -> String { "\(count) inactive" }

    /// An overview sources line: the quota card's status line, or "data not updated: timeout" for a failing read.
    static func integrationProblem(_ problem: IntegrationProblem) -> String {
        switch problem.kind {
        case .status(let status): quotaStatus(status, provider: problem.provider)
        case .readFailed(let reason): staleData(reason)
        }
    }

    /// "Process running", "Process ended at 14:30", "Not known".
    static func liveness(_ liveness: Liveness, now: Date) -> String {
        switch liveness {
        case .processAlive: "Process running"
        case .noProcess(let since): "Process ended \(updateTime(since, now: now))"
        case .unknown: "Not known"
        }
    }

    /// "pid 4242 · started at 14:58".
    static func process(pid: Int32, startedAt: Date?, now: Date) -> String {
        let pidText = "pid \(pid)"
        guard let startedAt else { return pidText }
        return "\(pidText)\(separator)started \(updateTime(startedAt, now: now))"
    }

    /// "Question · Database": the question's header, when it has one, in its label.
    static func questionLabel(header: String?) -> String {
        guard let header, !header.isEmpty else { return factQuestion }
        return "\(factQuestion)\(separator)\(header)"
    }

    /// "Options · Multiple answers allowed" when more than one option may be chosen.
    static func optionsLabel(multiSelect: Bool) -> String {
        multiSelect ? "\(factOptions)\(separator)\(multipleAnswers)" : factOptions
    }

    /// One option of a question: "· English".
    static func option(_ label: String) -> String { "\(middleDot) \(label)" }

    /// The label of a permission's summary: "Command" for `Bash`, "Request" for every other tool.
    static func requestSummaryLabel(tool: String?) -> String {
        tool == ClaudeHookKeys.bashTool ? factCommand : factRequest
    }

    /// The category of the API error that ended a Claude turn (`StopFailure`, Global Constraints).
    static func stopFailure(_ kind: StopFailureKind) -> String { ActivityCopy.stopFailure(kind) }

    static func waitReason(_ reason: WaitReason) -> String {
        switch reason {
        case .permission: "asks permission"
        case .question: "has a question"
        case .sandbox: "asks sandbox access"
        case .dialog: "has a dialog open"
        case .plan: "proposes a plan"
        }
    }
}
