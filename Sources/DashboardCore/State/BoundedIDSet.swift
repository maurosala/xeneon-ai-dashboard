/// A set of ids that keeps at most `limit`, forgetting the oldest first.
struct BoundedIDSet: Sendable {
    let limit: Int
    private var members: Set<String> = []
    /// Insertion order, oldest first.
    private var order: [String] = []

    init(limit: Int) {
        self.limit = limit
    }

    var count: Int { members.count }

    func contains(_ id: String) -> Bool { members.contains(id) }

    mutating func insert(_ id: String) {
        guard members.insert(id).inserted else { return }
        order.append(id)
        while order.count > limit { members.remove(order.removeFirst()) }
    }
}
