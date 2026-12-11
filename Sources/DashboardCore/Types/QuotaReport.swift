import Foundation

/// What the `quota` command reports: for each provider with a reading, its 5-hour and weekly windows as the quota
/// cards show them (`QuotaReportBuilder`). Encoded as JSON for agents and scripts (`QuotaReportFormatter`).
public struct QuotaReport: Encodable, Equatable, Sendable {
    public let generatedAt: Date
    public let providers: [ProviderQuotaReport]
}

public struct ProviderQuotaReport: Encodable, Equatable, Sendable {
    public let provider: Provider
    /// The reading the card shows (`QuotaSelection.primary`).
    public let source: QuotaSource
    public let observedAt: Date
    /// Whole seconds from `observedAt` to the report's `generatedAt`, never negative.
    public let ageSeconds: Int
    /// Two fresh readings of different sources more than `AppConstants.quotaDivergenceThreshold` points apart.
    public let sourcesDisagree: Bool
    public let fiveHour: QuotaWindowReport
    public let weekly: QuotaWindowReport
    /// Per model group (Antigravity), in provider order; empty for providers without groups.
    public let groups: [QuotaGroupReport]
}

public struct QuotaGroupReport: Encodable, Equatable, Sendable {
    public let name: String
    public let fiveHour: QuotaWindowReport
    public let weekly: QuotaWindowReport
}

/// One window. Percentages are rounded to one decimal; a value the status has none of is `nil` and left out of the
/// JSON.
public struct QuotaWindowReport: Encodable, Equatable, Sendable {
    public let status: QuotaWindowStatus
    public let remainingPercent: Double?
    public let usedPercent: Double?
    public let resetsAt: Date?
}

/// `LimitDisplay` by name: the states a quota card can show.
public enum QuotaWindowStatus: String, Encodable, Sendable {
    /// Read within `AppConstants.staleLimitsAge`.
    case official
    /// Read longer ago: the card prefixes "~".
    case estimated
    /// The window has not started: all of it is left.
    case notYetUsed
    /// The window has reset since the reading: no percentage until the next one.
    case resetSinceObserved
    /// The plan has no such window (a Codex plan with a weekly limit only).
    case notOffered
    /// No value.
    case unavailable
}
