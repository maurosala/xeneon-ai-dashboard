import Foundation

/// Decodes `agy usage --json`. Tolerant: unknown fields are ignored and a bucket that cannot be trusted is dropped;
/// only a wrong envelope throws.
enum AntigravityUsageDecoder {
    private typealias Keys = AntigravityCLIKeys
    private typealias Object = [String: Any]

    /// The reading of the primary group plus every group with a kept window: the primary first, the others in
    /// response order. `nil` when the output decodes but no bucket is kept: not a failure.
    static func limits(from data: Data, observedAt: Date) throws(AntigravityCLIError) -> ProviderLimits? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? Object else {
            throw .unsupportedFormat("not a JSON object")
        }
        guard root[Keys.status] as? String == Keys.successStatus else { throw .unsupportedFormat("status is not SUCCESS") }
        guard let rawGroups = ((root[Keys.command] as? Object)?[Keys.data] as? Object)?[Keys.groups] as? [Any] else {
            throw .unsupportedFormat("no groups")
        }
        let groups = primaryFirst(rawGroups.compactMap { ($0 as? Object).flatMap(group) })
        guard let primary = groups.first else { return nil }
        return ProviderLimits(
            provider: .antigravity, fiveHour: primary.fiveHour, weekly: primary.weekly, observedAt: observedAt,
            source: .antigravityCLI, groups: groups
        )
    }

    /// M6: the primary group (its windows fill the ring) is the first with a used window, one not `isNotYetUsed`;
    /// with none used, the first group. It moves to the front; the others keep the response order.
    private static func primaryFirst(_ groups: [QuotaGroupReading]) -> [QuotaGroupReading] {
        guard let index = groups.firstIndex(where: \.hasUsedWindow), index > 0 else { return groups }
        var ordered = groups
        ordered.insert(ordered.remove(at: index), at: 0)
        return ordered
    }

    /// A group with at least one kept window; a repeated window keeps the first bucket.
    private static func group(_ object: Object) -> QuotaGroupReading? {
        guard let name = object[Keys.name] as? String, let buckets = object[Keys.buckets] as? [Any] else { return nil }
        var fiveHour: LimitWindow?
        var weekly: LimitWindow?
        for case let bucket as Object in buckets {
            guard let (kind, window) = window(bucket) else { continue }
            switch kind {
            case .fiveHour: fiveHour = fiveHour ?? window
            case .weekly: weekly = weekly ?? window
            }
        }
        guard fiveHour != nil || weekly != nil else { return nil }
        return QuotaGroupReading(name: name, fiveHour: fiveHour, weekly: weekly)
    }

    private static func window(_ bucket: Object) -> (LimitWindowKind, LimitWindow)? {
        guard let spelling = bucket[Keys.window] as? String,
            let remaining = fraction(bucket[Keys.remainingFraction]),
            let reset = (bucket[Keys.resetTime] as? String).flatMap(TimestampParser.parse)
        else { return nil }
        let kind: LimitWindowKind
        let minutes: Int
        if Keys.weeklyWindows.contains(spelling) {
            (kind, minutes) = (.weekly, Keys.weeklyWindowMinutes)
        } else if Keys.fiveHourWindows.contains(spelling) {
            (kind, minutes) = (.fiveHour, Keys.fiveHourWindowMinutes)
        } else {
            return nil
        }
        let used = (1 - remaining) * Keys.percentScale
        return (kind, LimitWindow(usedPercent: used, windowMinutes: minutes, resetsAt: reset))
    }

    /// A JSON number (integer or double) in `0...1`; a string, a boolean or a value out of range is not one.
    private static func fraction(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let fraction = number.doubleValue
        return (0...1).contains(fraction) ? fraction : nil
    }
}
