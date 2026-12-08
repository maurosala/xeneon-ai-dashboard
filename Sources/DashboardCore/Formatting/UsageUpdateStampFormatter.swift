import Foundation

/// The time of the last limits update for the menu: "HH:mm", plus "yesterday" or "dd/MM" when not today.
/// Uses `calendar` (and its time zone) for both the day decision and the text.
public enum UsageUpdateStampFormatter {
    private static let timeFormat: Date.FormatString =
        "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)"
    private static let dayFormat: Date.FormatString = "\(day: .twoDigits)/\(month: .twoDigits)"
    private static let yesterdayOffset = -1

    public static func stamp(for date: Date, now: Date, calendar: Calendar = .autoupdatingCurrent) -> UsageUpdateStamp {
        UsageUpdateStamp(day: day(of: date, now: now, calendar: calendar),
                         time: format(date, timeFormat, calendar: calendar))
    }

    private static func day(of date: Date, now: Date, calendar: Calendar) -> UsageUpdateStamp.Day {
        if calendar.isDate(date, inSameDayAs: now) { return .today }
        if let yesterday = calendar.date(byAdding: .day, value: yesterdayOffset, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) { return .yesterday }
        return .date(format(date, dayFormat, calendar: calendar))
    }

    private static func format(_ date: Date, _ format: Date.FormatString, calendar: Calendar) -> String {
        date.formatted(Date.VerbatimFormatStyle(format: format,
                                                locale: Locale(identifier: AppConstants.timestampLocaleIdentifier),
                                                timeZone: calendar.timeZone, calendar: calendar))
    }
}
