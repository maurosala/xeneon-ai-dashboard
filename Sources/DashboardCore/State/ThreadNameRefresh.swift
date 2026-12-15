/// Which Codex threads to ask again for their name, and whether an answer changes the name shown (pure).
///
/// A rename made in Codex goes through Codex's own app-server, so no `thread/name/updated` reaches the dashboard's
/// connection: the threads the dashboard shows are asked again at every read, and only a different name is applied.
/// - The last name recorded is kept only for the threads still candidates (forgotten at the next `due`).
/// - A stopped thread (its exchange broke, or its answer will not change) is never due again; bounded by `limit`.
struct ThreadNameRefresh: Sendable {
    /// The last name recorded by thread id; "" when the thread has none.
    private var known: [String: String] = [:]
    private var stopped: BoundedIDSet

    init(limit: Int) {
        stopped = BoundedIDSet(limit: limit)
    }

    /// The `candidates` to ask now, sorted; forgets the names of the threads that are no longer candidates.
    mutating func due(_ candidates: Set<String>) -> [String] {
        known = known.filter { candidates.contains($0.key) }
        return candidates.filter { !stopped.contains($0) }.sorted()
    }

    /// Records the name `id` answered (`nil` or blank: none). Returns whether it differs from the last one recorded;
    /// a thread with nothing recorded yet counts as a change.
    mutating func record(_ id: String, name: String?) -> Bool {
        let name = name?.trimmingCharacters(in: .whitespaces) ?? ""
        defer { known[id] = name }
        return known[id] != name
    }

    /// `id` is not asked again.
    mutating func stop(_ id: String) {
        known[id] = nil
        stopped.insert(id)
    }
}
