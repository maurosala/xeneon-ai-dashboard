import Foundation

/// Text of the `quota` command: its arguments and messages (`QuotaCommand`) and its text output
/// (`QuotaReportFormatter.text`).
public enum QuotaCommandCopy {
    public static let subcommand = "quota"
    static let jsonFlag = "--json"
    static let providerFlag = "--provider"
    static let usage = "usage: xeneon-ai-dashboard-hook quota [--json] [--provider claude|codex|antigravity]"
    static let noReadings = "no quota readings yet: start Xeneon AI Dashboard and wait for its first update"
    static let unreadable = "cannot read the dashboard's quota readings: "
    static let unencodable = "cannot encode the quota report: "

    static let fiveHourLabel = "5h"
    static let weeklyLabel = "7d"
    static let indent = "  "
    static let columnGap = "  "
    static let groupSeparator = " · "
    static let estimatedPrefix = "~"
    static let percentSuffix = "%"
    static let left = "left"
    static let notYetUsedSuffix = "(not used yet)"
    static let resetSinceObserved = "reset since last read"
    static let notOffered = "no limit on this plan"
    static let unavailable = "no data"
    static let resets = "resets"
    static let sourcesDisagree = "sources disagree"
    static let read = "read"
    static let ago = "ago"
    static let secondsUnit = "s"
    static let minutesUnit = "min"
    static let hoursUnit = "h"
    /// Reset time on the report's day, on another day of the coming week, and six days away or more (with the date:
    /// the weekday alone would read as this week's).
    static let sameDayTimeFormat = "HH:mm"
    static let otherDayTimeFormat = "EEE HH:mm"
    static let distantDayTimeFormat = "EEE d MMM HH:mm"
}
