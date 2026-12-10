import Foundation

/// The burn rate as shown on a quota card: "0.4%/h", "12%/h", "—" when unknown.
public enum BurnFormatter {
    /// Below `wholeFrom` one decimal (a trailing ".0" dropped); from it, whole numbers.
    private static let wholeFrom = 9.95
    private static let unit = "%/h"
    private static let unknown = "—"

    public static func rate(_ value: Double?) -> String {
        guard let value else { return unknown }
        guard value < wholeFrom else { return String(format: "%.0f", value) + unit }
        var text = String(format: "%.1f", value)
        if text.hasSuffix(".0") { text.removeLast(2) }
        return text + unit
    }
}
