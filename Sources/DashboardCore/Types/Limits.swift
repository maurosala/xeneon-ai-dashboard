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
}

public struct ProviderLimits: Codable, Equatable, Sendable {
    public let provider: Provider
    public let fiveHour: LimitWindow?
    public let weekly: LimitWindow?
    public let observedAt: Date

    public init(provider: Provider, fiveHour: LimitWindow?, weekly: LimitWindow?, observedAt: Date) {
        self.provider = provider
        self.fiveHour = fiveHour
        self.weekly = weekly
        self.observedAt = observedAt
    }
}

public enum LimitDisplay: Equatable, Sendable {
    /// Official percentage from the provider.
    case official(Double, resetsAt: Date)
    /// Official percentage observed more than `AppConstants.staleLimitsAge` ago: shown with "~".
    case estimated(Double, resetsAt: Date)
    /// Window reset since the last observation: shown as "~0%".
    case resetSinceObserved(resetsAt: Date)
    /// No official data: shown as "n/d" with recent effective tokens.
    case unavailable(recentEffectiveTokens: Int)
}

public struct ProviderLimitDisplay: Equatable, Sendable {
    public let fiveHour: LimitDisplay
    public let weekly: LimitDisplay

    public init(fiveHour: LimitDisplay, weekly: LimitDisplay) {
        self.fiveHour = fiveHour
        self.weekly = weekly
    }
}

extension LimitDisplay {
    private static let percentScale: Double = 100

    /// Share of the window used (0...1); only official values (fresh or estimated) fill a ring or bar.
    public var fillFraction: Double {
        switch self {
        case .official(let percent, _), .estimated(let percent, _): min(max(percent / Self.percentScale, 0), 1)
        case .resetSinceObserved, .unavailable: 0
        }
    }
}
