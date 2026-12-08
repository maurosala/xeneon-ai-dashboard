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

    // Ingestion
    public static let jsonlExtension = "jsonl"
    public static let codexRolloutPrefix = "rollout-"
    /// `hook-events.jsonl` is rotated to `hook-events.jsonl.1` once more than this many bytes were consumed.
    public static let hookLogRotationBytes: UInt64 = 5 * 1024 * 1024
    public static let rotatedLogSuffix = ".1"
    /// Large logs are read and stored in pieces of about this size, bounding memory on the first run.
    public static let ingestReadChunkBytes = 16 * 1024 * 1024
}
