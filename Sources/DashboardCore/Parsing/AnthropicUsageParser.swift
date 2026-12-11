import Foundation

/// Parses the Anthropic usage endpoint response (`five_hour` / `seven_day`, each with `utilization` 0-100 and ISO 8601
/// `resets_at`). Other fields are ignored; a missing, null or malformed window is nil. A window with `resets_at` null
/// has not started (no message since the last one ended): it is read as not yet used.
/// Never throws: nil when no window could be read.
public enum AnthropicUsageParser {
    private typealias K = AnthropicUsageKeys

    public static func parse(data: Data, observedAt: Date) -> ProviderLimits? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let fiveHour = window(root[K.fiveHourWindow], minutes: AppConstants.fiveHourMinutes)
        let weekly = window(root[K.sevenDayWindow], minutes: AppConstants.weeklyMinutes)
        guard fiveHour != nil || weekly != nil else { return nil }
        return ProviderLimits(provider: .claude, fiveHour: fiveHour, weekly: weekly, observedAt: observedAt, source: .anthropicAPI)
    }

    private static func window(_ value: Any?, minutes: Int) -> LimitWindow? {
        guard let raw = value as? [String: Any], let used = number(raw[K.utilization]) else { return nil }
        if raw[K.resetsAt] is NSNull { return .notYetUsed(usedPercent: used, windowMinutes: minutes) }
        guard let resetsAt = (raw[K.resetsAt] as? String).flatMap(TimestampParser.parse) else { return nil }
        return LimitWindow(usedPercent: used, windowMinutes: minutes, resetsAt: resetsAt)
    }

    /// JSON numbers only: `NSNumber` bridging would also accept booleans, which are not percentages.
    private static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.doubleValue
    }
}
