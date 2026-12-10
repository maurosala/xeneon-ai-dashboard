import Foundation

/// The burn rate as shown on a quota card: "0.4%/h", "12%/h", "—" when unknown.
public enum BurnFormatter {
    /// Below `AppConstants.burnWholeNumberFrom` one decimal (a trailing ".0" dropped); from it, whole numbers.
    public static func rate(_ value: Double?) -> String {
        guard let value else { return BurnCopy.unknown }
        guard value < AppConstants.burnWholeNumberFrom else { return String(format: "%.0f", value) + BurnCopy.unit }
        var text = String(format: "%.1f", value)
        if text.hasSuffix(".0") { text.removeLast(2) }
        return text + BurnCopy.unit
    }
}
