import Foundation

/// Renders the `quota` command's report: JSON for agents and scripts, text for people.
public enum QuotaReportFormatter {
    private typealias Copy = QuotaCommandCopy
    private static let secondsPerMinute = 60
    private static let secondsPerHour = 3600
    /// From this many days ahead a reset time carries its date.
    private static let distantDays = 6

    /// Sorted keys, ISO 8601 dates in UTC; a `nil` value is left out.
    public static func json(_ report: QuotaReport) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(report)
    }

    /// One block per provider: a heading with source and age, a line per window, then the groups when there are two
    /// or more. Reset times in `timeZone`. Ends with a newline.
    public static func text(_ report: QuotaReport, now: Date, timeZone: TimeZone) -> String {
        report.providers.map { block($0, now: now, timeZone: timeZone) }.joined()
    }

    private static func block(_ provider: ProviderQuotaReport, now: Date, timeZone: TimeZone) -> String {
        var details = "\(provider.source.rawValue), \(Copy.read) \(age(provider.ageSeconds)) \(Copy.ago)"
        if provider.sourcesDisagree { details += Copy.groupSeparator + Copy.sourcesDisagree }
        var lines = ["\(provider.provider.rawValue)\(Copy.columnGap)(\(details))"]
        lines.append(Copy.indent + Copy.fiveHourLabel + Copy.columnGap + window(provider.fiveHour, now: now, timeZone: timeZone))
        lines.append(Copy.indent + Copy.weeklyLabel + Copy.columnGap + window(provider.weekly, now: now, timeZone: timeZone))
        if provider.groups.count > 1 {
            let width = provider.groups.map(\.name.count).max() ?? 0
            lines += provider.groups.map { group in
                let name = group.name.padding(toLength: width, withPad: " ", startingAt: 0)
                return Copy.indent + name + Copy.columnGap
                    + Copy.fiveHourLabel + " " + amount(group.fiveHour) + Copy.groupSeparator
                    + Copy.weeklyLabel + " " + amount(group.weekly)
            }
        }
        return lines.map { $0 + "\n" }.joined()
    }

    /// The amount and, when the window has one, its reset time.
    private static func window(_ window: QuotaWindowReport, now: Date, timeZone: TimeZone) -> String {
        guard let resetsAt = window.resetsAt, window.status != .resetSinceObserved else { return amount(window) }
        return amount(window) + Copy.columnGap + Copy.resets + " " + time(resetsAt, now: now, timeZone: timeZone)
    }

    private static func amount(_ window: QuotaWindowReport) -> String {
        switch window.status {
        case .resetSinceObserved: return Copy.resetSinceObserved
        case .notOffered: return Copy.notOffered
        case .unavailable: return Copy.unavailable
        case .official, .estimated, .notYetUsed:
            guard let remaining = window.remainingPercent else { return Copy.unavailable }
            let prefix = window.status == .estimated ? Copy.estimatedPrefix : ""
            let text = prefix + percent(remaining) + Copy.percentSuffix + " " + Copy.left
            return window.status == .notYetUsed ? text + " " + Copy.notYetUsedSuffix : text
        }
    }

    /// One decimal at most: "56", "88.2".
    private static func percent(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }

    private static func age(_ seconds: Int) -> String {
        if seconds < secondsPerMinute { return "\(seconds) \(Copy.secondsUnit)" }
        if seconds < secondsPerHour { return "\(seconds / secondsPerMinute) \(Copy.minutesUnit)" }
        return "\(seconds / secondsPerHour) \(Copy.hoursUnit)"
    }

    private static func time(_ date: Date, now: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AppConstants.timestampLocaleIdentifier)
        formatter.timeZone = timeZone
        formatter.dateFormat = timeFormat(date, now: now, calendar: calendar)
        return formatter.string(from: date)
    }

    private static func timeFormat(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return Copy.sameDayTimeFormat }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return days >= distantDays ? Copy.distantDayTimeFormat : Copy.otherDayTimeFormat
    }
}
