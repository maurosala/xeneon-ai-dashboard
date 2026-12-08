import Foundation

/// Combines limits from different sources (Anthropic API, status line, Codex) window by window, so a source that
/// knows only one window, or an older observation, never erases what another one saw more recently.
enum LimitsMerger {
    /// An incoming window wins when it is present and the incoming observation is not older than the stored one, or
    /// when the stored window is missing. `observedAt` of the result is the latest of the two.
    static func merge(_ incoming: ProviderLimits, into stored: ProviderLimits?) -> ProviderLimits {
        guard let stored else { return incoming }
        let incomingIsCurrent = incoming.observedAt >= stored.observedAt
        func pick(_ new: LimitWindow?, _ old: LimitWindow?) -> LimitWindow? {
            guard let new else { return old }
            return incomingIsCurrent || old == nil ? new : old
        }
        return ProviderLimits(
            provider: incoming.provider,
            fiveHour: pick(incoming.fiveHour, stored.fiveHour),
            weekly: pick(incoming.weekly, stored.weekly),
            observedAt: max(incoming.observedAt, stored.observedAt)
        )
    }
}

extension UsageStore {
    /// Merges `limits` with what is stored for its provider and saves the result.
    func saveMergingLimits(_ limits: ProviderLimits) throws {
        try saveLimits(LimitsMerger.merge(limits, into: latestLimits(for: limits.provider)))
    }
}
