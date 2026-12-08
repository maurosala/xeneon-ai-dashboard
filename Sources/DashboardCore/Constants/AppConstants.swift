import Foundation

public enum AppConstants {
    // Session state expiry (seconds)
    public static let finishedWaitExpiry: TimeInterval = 2 * 3600
    public static let workingIdleExpiry: TimeInterval = 10 * 60
    public static let recentSessionWindow: TimeInterval = 24 * 3600

    // Statistics
    public static let statsDays = 14
    public static let topProjectsCount = 3

    // Timing (seconds)
    public static let ingestDebounce: TimeInterval = 0.5
    public static let clockTick: TimeInterval = 5

    // Limit windows (minutes)
    public static let fiveHourMinutes = 300
    public static let weeklyMinutes = 10080

    // Data file names
    public static let databaseFileName = "dashboard.sqlite"
    public static let hookEventsFileName = "hook-events.jsonl"
    public static let claudeLimitsFileName = "claude-limits.json"
    public static let originalStatusLineFileName = "original-statusline.json"
}
