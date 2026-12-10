import Foundation

/// When a quota card's reading was taken, at the card's top right: "14:47" today, "yesterday 23:40" yesterday,
/// "30/11 14:07" before. `calendar` (and its time zone) decides the day and the time (`UsageUpdateStampFormatter`).
public enum QuotaFreshnessFormatter {
    public static func stamp(observedAt: Date, now: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        let stamp = UsageUpdateStampFormatter.stamp(for: observedAt, now: now, calendar: calendar)
        switch stamp.day {
        case .today: return stamp.time
        case .yesterday: return "\(QuotaCopy.yesterday) \(stamp.time)"
        case .date(let day): return "\(day) \(stamp.time)"
        }
    }
}
