/// An `agy` version `MAJOR.MINOR.PATCH`.
struct AntigravityVersion: Comparable, Equatable, Sendable {
    private let components: [Int]

    /// Accepts `1.5.26` and a `--version` output such as `agy 1.5.26` or `antigravity 1.5.26\n`: the first
    /// whitespace-separated token that is a version.
    init?(_ text: String) {
        for token in text.split(whereSeparator: \.isWhitespace) {
            let parts = token.split(separator: ".", omittingEmptySubsequences: false)
            let numbers = parts.compactMap { Int($0) }
            if parts.count == Self.componentCount, numbers.count == parts.count, numbers.allSatisfy({ $0 >= 0 }) {
                components = numbers
                return
            }
        }
        return nil
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }

    private static let componentCount = 3
}
