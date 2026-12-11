import Foundation

/// How fast a quota window is being used: the current rate and a sparkline, in % of the window per hour.
public struct QuotaBurn: Equatable, Sendable {
    /// Mean rate over the last `AppConstants.burnCurrentSpan`; nil with fewer than two samples in it.
    public let current: Double?
    /// `AppConstants.burnBucketCount` rates, oldest first; nil where no sample fell in the bucket.
    public let buckets: [Double?]

    /// `samples` belong to one provider and one window, in any order. Each consecutive pair is an interval whose
    /// rate is the percentage gained per hour; a drop is a reset and counts as 0.
    public static func make(samples: [QuotaSample], now: Date) -> QuotaBurn {
        let cutoff = now.addingTimeInterval(-AppConstants.burnChartSpan)
        let ordered = samples.sorted { $0.observedAt < $1.observedAt }
        // Only the chart span is drawn: keep the one sample before the cutoff so the first interval is complete.
        let firstInSpan = ordered.firstIndex { $0.observedAt >= cutoff } ?? ordered.count
        let sorted = Array(ordered[max(0, firstInSpan - 1)...])
        let intervals = zip(sorted, sorted.dropFirst()).map(Interval.init)

        let currentStart = now.addingTimeInterval(-AppConstants.burnCurrentSpan)
        let recent = sorted.filter { $0.observedAt >= currentStart && $0.observedAt <= now }
        let current = recent.count >= 2 ? meanRate(intervals, from: currentStart, to: now) : nil

        let chartStart = now.addingTimeInterval(-AppConstants.burnChartSpan)
        let buckets: [Double?] = (0..<AppConstants.burnBucketCount).map { index in
            let start = chartStart.addingTimeInterval(Double(index) * AppConstants.burnBucketSpan)
            let end = start.addingTimeInterval(AppConstants.burnBucketSpan)
            guard sorted.contains(where: { $0.observedAt >= start && $0.observedAt < end }) else { return nil }
            return meanRate(intervals, from: start, to: end)
        }
        return QuotaBurn(current: current, buckets: buckets)
    }

    private struct Interval {
        let start: Date
        let end: Date
        let rate: Double

        init(_ first: QuotaSample, _ second: QuotaSample) {
            start = first.observedAt
            end = second.observedAt
            let hours = end.timeIntervalSince(start) / 3600
            rate = hours > 0 ? max(0, second.usedPercent - first.usedPercent) / hours : 0
        }
    }

    /// Mean of the interval rates over [from, to], weighted by the overlap; nil when nothing overlaps.
    private static func meanRate(_ intervals: [Interval], from: Date, to: Date) -> Double? {
        var weighted = 0.0
        var total = 0.0
        for interval in intervals {
            let overlap = min(interval.end, to).timeIntervalSince(max(interval.start, from))
            guard overlap > 0 else { continue }
            weighted += interval.rate * overlap
            total += overlap
        }
        return total > 0 ? weighted / total : nil
    }
}

extension QuotaBurn {
    /// The burn a quota card shows for the ring's window `kind`: none when that window has no burn, and none unless
    /// the ring shows a percentage (official or estimated), even with samples left from the window before.
    public static func shown(
        in burns: [LimitWindowKind: QuotaBurn]?, kind: LimitWindowKind, window: LimitDisplay
    ) -> QuotaBurn? {
        switch window {
        case .official, .estimated: return burns?[kind]
        case .notYetUsed, .resetSinceObserved, .notOffered, .unavailable: return nil
        }
    }
}
