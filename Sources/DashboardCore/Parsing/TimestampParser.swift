import Foundation

/// Parses ISO 8601 timestamps with or without fractional seconds.
/// Format styles are Sendable value types: no per-call formatter allocation, safe under strict concurrency.
public enum TimestampParser {
    private static let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let withoutFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    public static func parse(_ string: String) -> Date? {
        if let date = try? withFraction.parse(string) { return date }
        return try? withoutFraction.parse(string)
    }
}
