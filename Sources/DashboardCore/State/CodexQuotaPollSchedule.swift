import Foundation

/// When to read the Codex quotas: every `codexQuotaVisibleInterval` while the window is visible, every
/// `codexQuotaHiddenInterval` while hidden, never while the displays sleep (the app reads once on wake). Each
/// consecutive failure doubles the interval (`usagePollBackoffFactor`) up to `usagePollMaxBackoff`.
public enum CodexQuotaPollSchedule {
    /// What is left of the interval since `lastReadAt`, clamped to `0...interval` (a clock set back never postpones
    /// a read beyond one interval); at once when nothing was read yet; `nil` while the displays sleep.
    public static func delay(
        lastReadAt: Date?, now: Date, visible: Bool, displaysAsleep: Bool, failures: Int
    ) -> TimeInterval? {
        guard !displaysAsleep else { return nil }
        guard let lastReadAt else { return 0 }
        let interval = backedOff(
            visible ? AppConstants.codexQuotaVisibleInterval : AppConstants.codexQuotaHiddenInterval, failures: failures
        )
        return min(max(interval - now.timeIntervalSince(lastReadAt), 0), interval)
    }

    /// `base · factor^failures`, capped (also when the power overflows to infinity).
    private static func backedOff(_ base: TimeInterval, failures: Int) -> TimeInterval {
        let factor = pow(AppConstants.usagePollBackoffFactor, Double(max(failures, 0)))
        return min(base * factor, AppConstants.usagePollMaxBackoff)
    }
}
