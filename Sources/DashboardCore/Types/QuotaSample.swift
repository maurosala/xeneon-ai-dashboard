import Foundation

/// One reading of a quota window's used percentage; the input of the burn rate. Only provider, window,
/// percentage and time: nothing about the work being done.
public struct QuotaSample: Equatable, Sendable {
    public let provider: Provider
    public let window: LimitWindowKind
    public let usedPercent: Double
    public let observedAt: Date

    public init(provider: Provider, window: LimitWindowKind, usedPercent: Double, observedAt: Date) {
        self.provider = provider
        self.window = window
        self.usedPercent = usedPercent
        self.observedAt = observedAt
    }
}

/// Which readings are worth keeping.
public enum QuotaSampleFilter {
    /// True when there is no earlier sample, or `sample` is newer than `last` and is not the same percentage
    /// repeated within `AppConstants.quotaSampleDuplicateSpan`.
    public static func accepts(_ sample: QuotaSample, after last: QuotaSample?) -> Bool {
        guard let last else { return true }
        let elapsed = sample.observedAt.timeIntervalSince(last.observedAt)
        guard elapsed > 0 else { return false }
        return !(sample.usedPercent == last.usedPercent && elapsed < AppConstants.quotaSampleDuplicateSpan)
    }
}
