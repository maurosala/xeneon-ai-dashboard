import Foundation

public struct LimitWindow: Codable, Equatable, Sendable {
    public let usedPercent: Double
    public let windowMinutes: Int
    public let resetsAt: Date

    public init(usedPercent: Double, windowMinutes: Int, resetsAt: Date) {
        self.usedPercent = usedPercent
        self.windowMinutes = windowMinutes
        self.resetsAt = resetsAt
    }

    /// The window has not started: its reset is at or before the Unix epoch, or anyway before 2000 (no stored field,
    /// so saved readings decode as before).
    public var isNotYetUsed: Bool { resetsAt < AppConstants.notYetUsedResetCutoff }

    /// A window that has not started, for a source that says so without a reset: its reset is the Unix epoch.
    static func notYetUsed(usedPercent: Double, windowMinutes: Int) -> LimitWindow {
        LimitWindow(usedPercent: usedPercent, windowMinutes: windowMinutes, resetsAt: Date(timeIntervalSince1970: 0))
    }
}

/// Where a quota reading came from. Readings of different sources are stored and shown apart, never merged.
public enum QuotaSource: String, Codable, CaseIterable, Sendable {
    /// The status line `rate_limits` relayed by a Claude session (a passive snapshot).
    case statusLine
    /// The Anthropic usage endpoint (a provider fetch).
    case anthropicAPI
    /// The `rate_limits` of a Codex rollout (a passive snapshot).
    case codexRollout
    /// The Codex app-server `account/rateLimits/read` (a provider fetch).
    case codexAppServer
    /// The Antigravity CLI `agy usage --json` (a provider fetch).
    case antigravityCLI
    /// Rows saved before sources existed.
    case unknown

    /// The Anthropic API, the Codex app-server and the Antigravity CLI ask the provider; the other sources are
    /// snapshots taken from sessions.
    public var isProviderFetch: Bool { self == .anthropicAPI || self == .codexAppServer || self == .antigravityCLI }
}

/// The windows of one model group of a provider (Antigravity groups its models; each group has its own quota).
public struct QuotaGroupReading: Codable, Equatable, Sendable {
    public let name: String
    public let fiveHour: LimitWindow?
    public let weekly: LimitWindow?

    public init(name: String, fiveHour: LimitWindow?, weekly: LimitWindow?) {
        self.name = name
        self.fiveHour = fiveHour
        self.weekly = weekly
    }

    /// At least one window has started (not `LimitWindow.isNotYetUsed`).
    var hasUsedWindow: Bool { [fiveHour, weekly].contains { $0.map { !$0.isNotYetUsed } ?? false } }
}

public struct ProviderLimits: Codable, Equatable, Sendable {
    public let provider: Provider
    public let fiveHour: LimitWindow?
    public let weekly: LimitWindow?
    public let observedAt: Date
    /// `nil` in rows saved before sources existed: read as `unknown` (`quotaSource`).
    public let source: QuotaSource?
    /// Per model group, in provider order; `nil` for providers without groups and in rows saved before groups existed.
    public let groups: [QuotaGroupReading]?
    /// Windows the provider's own fetch says the plan does not have (a Codex plan with a weekly limit only); `nil`
    /// when none, for passive snapshots, and in rows saved before this existed. A window listed here is absent.
    public let windowsNotOffered: [LimitWindowKind]?

    public init(
        provider: Provider, fiveHour: LimitWindow?, weekly: LimitWindow?, observedAt: Date, source: QuotaSource? = nil,
        groups: [QuotaGroupReading]? = nil, windowsNotOffered: [LimitWindowKind]? = nil
    ) {
        self.provider = provider
        self.fiveHour = fiveHour
        self.weekly = weekly
        self.observedAt = observedAt
        self.source = source
        self.groups = groups
        self.windowsNotOffered = windowsNotOffered
    }

    /// Whether the plan has no window of `kind` (`windowsNotOffered`).
    public func isNotOffered(_ kind: LimitWindowKind) -> Bool {
        windowsNotOffered?.contains(kind) ?? false
    }

    public var quotaSource: QuotaSource { source ?? .unknown }
}

public enum LimitDisplay: Equatable, Sendable {
    /// Official percentage from the provider.
    case official(Double, resetsAt: Date)
    /// Official percentage observed more than `AppConstants.staleLimitsAge` ago: shown with "~".
    case estimated(Double, resetsAt: Date)
    /// Window reset since the last observation: no percentage, shown as awaiting an update.
    case resetSinceObserved(resetsAt: Date)
    /// A window that has not started (`LimitWindow.isNotYetUsed`): its share (100 % remaining when untouched), shown as
    /// "not yet used", never as awaiting an update or as an estimate.
    case notYetUsed(Double)
    /// The plan has no such window (`ProviderLimits.windowsNotOffered`): no percentage, never shown as missing data.
    case notOffered
    /// No official data: shown as "—" ("Not available") with recent effective tokens.
    case unavailable(recentEffectiveTokens: Int)
}

/// The windows of one model group as a card shows them (`QuotaGroupReading` through the same display rule as the
/// primary windows: `DashboardStateBuilder.display`).
public struct QuotaGroupDisplay: Equatable, Sendable {
    public let name: String
    public let fiveHour: LimitDisplay
    public let weekly: LimitDisplay

    public init(name: String, fiveHour: LimitDisplay, weekly: LimitDisplay) {
        self.name = name
        self.fiveHour = fiveHour
        self.weekly = weekly
    }

    /// The display of one window: a group row shows the one `QuotaWindowChoice` picks.
    public func window(_ kind: LimitWindowKind) -> LimitDisplay {
        switch kind {
        case .fiveHour: fiveHour
        case .weekly: weekly
        }
    }
}

public struct ProviderLimitDisplay: Equatable, Sendable {
    public let fiveHour: LimitDisplay
    public let weekly: LimitDisplay
    /// Source of the primary reading (`unknown` without readings).
    public let source: QuotaSource
    /// When the primary reading was taken; `nil` without readings.
    public let observedAt: Date?
    /// Two fresh readings differ by more than `AppConstants.quotaDivergenceThreshold` points in a window.
    public let isDivergent: Bool
    /// The primary reading's model groups, in provider order, the primary group first; empty for providers without
    /// groups (Claude, Codex) and for readings saved before groups existed.
    public let groups: [QuotaGroupDisplay]

    public init(
        fiveHour: LimitDisplay, weekly: LimitDisplay,
        source: QuotaSource = .unknown, observedAt: Date? = nil, isDivergent: Bool = false,
        groups: [QuotaGroupDisplay] = []
    ) {
        self.fiveHour = fiveHour
        self.weekly = weekly
        self.source = source
        self.observedAt = observedAt
        self.isDivergent = isDivergent
        self.groups = groups
    }
}

extension LimitDisplay {
    private static let percentScale: Double = 100

    /// Share of the window still available (0...1): what the quota cards' ring and bar fill. Only official values
    /// (fresh or estimated) fill; 0 without one, never an invented level.
    public var remainingFraction: Double {
        (remainingPercent ?? 0) / Self.percentScale
    }

    /// Whether the window was read (official, estimated, not yet used or reset since observed): `QuotaWindowChoice`
    /// shows it. A window without data or one the plan does not have is not.
    public var hasReading: Bool {
        switch self {
        case .unavailable, .notOffered: false
        case .official, .estimated, .notYetUsed, .resetSinceObserved: true
        }
    }

    /// Share of the window still available (0...100); `nil` without an official value. Over quota (used > 100) gives
    /// 0; a corrupt used share never reaches here (`DashboardStateBuilder.display` makes it unavailable).
    public var remainingPercent: Double? {
        switch self {
        case .official(let percent, _), .estimated(let percent, _), .notYetUsed(let percent):
            min(max(Self.percentScale - percent, 0), Self.percentScale)
        case .resetSinceObserved, .notOffered, .unavailable: nil
        }
    }
}

extension ProviderLimitDisplay {
    /// What a window's bar fills (0...1): the window's own remaining share. A window the plan does not limit
    /// (`notOffered`) has none, so what is left there is bounded by the other window: its bar follows that one.
    public func barFraction(_ kind: LimitWindowKind) -> Double {
        let shown = window(kind) == .notOffered ? window(kind.other) : window(kind)
        return shown.remainingFraction
    }

    /// A reading was taken: a display of a provider never read (`unavailable` windows only) has none.
    public var hasReading: Bool { observedAt != nil }

    /// The groups a card lists under its ring and secondary row: all but the primary one, whose windows those already
    /// show.
    public var groupsAfterPrimary: [QuotaGroupDisplay] { Array(groups.dropFirst()) }

    /// The primary group's name, which the card shows by its ring when other groups are listed too, so the ring is
    /// attributable; nil with one group or none (the header already says whose quota it is).
    public var primaryGroupName: String? { groups.count > 1 ? groups.first?.name : nil }

    /// The display of one window: the card's ring shows the chosen one, its secondary row the other.
    public func window(_ kind: LimitWindowKind) -> LimitDisplay {
        switch kind {
        case .fiveHour: fiveHour
        case .weekly: weekly
        }
    }
}
