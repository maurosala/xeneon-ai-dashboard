import Foundation

/// How fresh a quota card's reading is: "letta alle 15:47" today, "ultimo dato: ieri 23:59" yesterday,
/// "ultimo dato: 30/11 14:07" before. `calendar` (and its time zone) decides the day and the time
/// (`UsageUpdateStampFormatter`).
public enum QuotaFreshnessFormatter {
    public static func text(observedAt: Date, now: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        let stamp = UsageUpdateStampFormatter.stamp(for: observedAt, now: now, calendar: calendar)
        switch stamp.day {
        case .today: return "\(QuotaCopy.readAt) \(stamp.time)"
        case .yesterday: return "\(QuotaCopy.lastData) \(QuotaCopy.yesterday) \(stamp.time)"
        case .date(let day): return "\(QuotaCopy.lastData) \(day) \(stamp.time)"
        }
    }
}
