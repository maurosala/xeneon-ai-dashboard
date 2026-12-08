import Foundation

/// Parses Claude plan limits from a JSON object with a top-level `rate_limits` key:
/// either the full status-line stdin or the saved `claude-limits.json` (`{"observed_at":…,"rate_limits":…}`).
/// A top-level `observed_at` (epoch s) wins over the `observedAt` argument.
/// Never throws: missing or unknown shapes yield nil.
public enum ClaudeLimitsParser {
    public static func parse(data: Data, observedAt: Date) -> ProviderLimits? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rates = root[ClaudeIntegrationKeys.rateLimits] as? [String: Any]
        else { return nil }

        let fiveHour = window(rates[ClaudeIntegrationKeys.fiveHourWindow], minutes: AppConstants.fiveHourMinutes)
        let weekly = window(rates[ClaudeIntegrationKeys.sevenDayWindow], minutes: AppConstants.weeklyMinutes)
        guard fiveHour != nil || weekly != nil else { return nil }

        let observed = number(root[ClaudeIntegrationKeys.observedAt]).map(Date.init(timeIntervalSince1970:))
        return ProviderLimits(provider: .claude, fiveHour: fiveHour, weekly: weekly, observedAt: observed ?? observedAt, source: .statusLine)
    }

    private static func window(_ value: Any?, minutes: Int) -> LimitWindow? {
        guard let raw = value as? [String: Any],
              let used = number(raw[ClaudeIntegrationKeys.usedPercentage]),
              let resetsAt = date(raw[ClaudeIntegrationKeys.resetsAt])
        else { return nil }
        return LimitWindow(usedPercent: used, windowMinutes: minutes, resetsAt: resetsAt)
    }

    /// JSON numbers only: `NSNumber` bridging would also accept booleans, which are not percentages.
    private static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.doubleValue
    }

    private static func date(_ value: Any?) -> Date? {
        if let seconds = number(value) { return Date(timeIntervalSince1970: seconds) }
        return (value as? String).flatMap(TimestampParser.parse)
    }
}
