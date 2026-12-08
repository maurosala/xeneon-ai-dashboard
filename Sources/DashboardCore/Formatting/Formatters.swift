import Foundation

/// Short durations for the dashboard: "<1m", "6m", "1h 48m", "3g 5h".
public enum DurationFormatter {
    private static let secondsPerMinute = 60
    private static let minutesPerHour = 60
    private static let hoursPerDay = 24

    public static func short(_ interval: TimeInterval) -> String {
        let totalMinutes = max(Int(interval), 0) / secondsPerMinute
        guard totalMinutes > 0 else { return AppConstants.lessThanOneMinute }
        let minutes = totalMinutes % minutesPerHour
        let totalHours = totalMinutes / minutesPerHour
        guard totalHours > 0 else { return "\(minutes)\(AppConstants.minuteSuffix)" }
        let hours = totalHours % hoursPerDay
        let days = totalHours / hoursPerDay
        guard days > 0 else { return join(totalHours, AppConstants.hourSuffix, minutes, AppConstants.minuteSuffix) }
        return join(days, AppConstants.daySuffix, hours, AppConstants.hourSuffix)
    }

    /// "1h 48m", or just "2h" when the smaller part is zero.
    private static func join(_ major: Int, _ majorSuffix: String, _ minor: Int, _ minorSuffix: String) -> String {
        let head = "\(major)\(majorSuffix)"
        return minor == 0 ? head : "\(head) \(minor)\(minorSuffix)"
    }
}

/// Compact token counts with Italian decimal comma: "950", "12,3k", "4,1M".
public enum TokenFormatter {
    private static let promotionThreshold: Double = 1000
    private static let tenths: Double = 10

    public static func compact(_ value: Int) -> String {
        let amount = Double(max(value, 0))
        let units = AppConstants.tokenUnits
        guard var index = units.lastIndex(where: { amount >= $0.size }) else { return "\(max(value, 0))" }
        // Rounding may reach the next magnitude (999 960 → "1000k" → "1M").
        if rounded(amount / units[index].size) >= promotionThreshold, index + 1 < units.count {
            index += 1
        }
        return number(amount / units[index].size) + units[index].suffix
    }

    private static func rounded(_ scaled: Double) -> Double {
        scaled < AppConstants.tokenDecimalLimit ? (scaled * tenths).rounded() / tenths : scaled.rounded()
    }

    private static func number(_ scaled: Double) -> String {
        let tenthsCount = Int((rounded(scaled) * tenths).rounded())
        let whole = tenthsCount / Int(tenths)
        let fraction = tenthsCount % Int(tenths)
        return fraction == 0 ? "\(whole)" : "\(whole)\(AppConstants.decimalSeparator)\(fraction)"
    }
}

/// Whole percentages: 33.5 → "34%". Negative values show as "0%".
public enum PercentFormatter {
    private static let percentPerUnit: Double = 100

    public static func whole(_ percent: Double) -> String {
        "\(Int(max(percent, 0).rounded()))\(AppConstants.percentSuffix)"
    }

    /// A 0...1 share as a whole percentage: 0.38 → "38%".
    public static func whole(fraction: Double) -> String {
        whole(fraction * percentPerUnit)
    }
}
