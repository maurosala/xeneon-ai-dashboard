/// A set that keeps at most `limit` members, forgetting the oldest first.
struct BoundedSet<Element: Hashable & Sendable>: Sendable {
    let limit: Int
    private var members: Set<Element> = []
    /// Insertion order, oldest first.
    private var order: [Element] = []

    init(limit: Int) {
        self.limit = limit
    }

    var count: Int { members.count }

    func contains(_ member: Element) -> Bool { members.contains(member) }

    /// - Returns: whether `member` was not held yet.
    @discardableResult
    mutating func insert(_ member: Element) -> Bool {
        guard members.insert(member).inserted else { return false }
        order.append(member)
        while order.count > limit { members.remove(order.removeFirst()) }
        return true
    }
}

/// The ids a ledger already handled (`TitleLookupLedger`).
typealias BoundedIDSet = BoundedSet<String>
