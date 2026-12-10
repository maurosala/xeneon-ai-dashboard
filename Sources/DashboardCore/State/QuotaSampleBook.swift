import Foundation

/// The quota samples of the last `AppConstants.quotaSampleRetention`, in memory, by provider and window; the source of
/// the burn in the state. Persisting them is the engine's job.
struct QuotaSampleBook {
    private var samples: [Provider: [LimitWindowKind: [QuotaSample]]] = [:]

    /// Adds samples read from the store, oldest first, without any filtering.
    mutating func load(_ stored: [QuotaSample]) {
        for sample in stored.sorted(by: { $0.observedAt < $1.observedAt }) {
            samples[sample.provider, default: [:]][sample.window, default: []].append(sample)
        }
    }

    /// The samples the official readings of `limits` give that are worth keeping (`QuotaSampleFilter`), already added.
    /// Estimates, windows reset since observed, not yet used and unavailable windows add nothing.
    mutating func record(_ limits: [Provider: ProviderLimitDisplay]) -> [QuotaSample] {
        var accepted: [QuotaSample] = []
        for (provider, display) in limits {
            guard let observedAt = display.observedAt else { continue }
            for window in LimitWindowKind.allCases {
                guard case .official(let used, _) = display.window(window) else { continue }
                let sample = QuotaSample(provider: provider, window: window, usedPercent: used, observedAt: observedAt)
                guard QuotaSampleFilter.accepts(sample, after: samples[provider]?[window]?.last) else { continue }
                samples[provider, default: [:]][window, default: []].append(sample)
                accepted.append(sample)
            }
        }
        return accepted
    }

    /// Forgets the samples observed before `cutoff`.
    mutating func prune(before cutoff: Date) {
        for provider in samples.keys {
            for window in samples[provider]?.keys.map({ $0 }) ?? [] {
                samples[provider]?[window]?.removeAll { $0.observedAt < cutoff }
            }
        }
    }

    /// The burn of every window that has samples.
    func burn(now: Date) -> [Provider: [LimitWindowKind: QuotaBurn]] {
        samples.mapValues { byWindow in
            byWindow.compactMapValues { $0.isEmpty ? nil : QuotaBurn.make(samples: $0, now: now) }
        }.filter { !$0.value.isEmpty }
    }
}
