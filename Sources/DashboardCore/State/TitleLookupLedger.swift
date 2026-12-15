import Foundation

/// Which session ids to ask a provider for a title now (pure; the caller passes the time).
///
/// - An id is pending from its first sight (`due`) until it is settled: by an answer that ends the asking (`settle`),
///   by `policy.maxEmptyAnswers` empty answers, by `policy.maxFailures` broken exchanges, or by being older than
///   `policy.window` since its first sight.
/// - A pending id is due again `policy.minimumInterval` after its last lookup.
/// - Bounded: settled ids in a `BoundedIDSet`, pending ids at most `policy.limit` (the first seen forgotten first,
///   never one added by the same `due` call: a new id with no room waits for a later call).
struct TitleLookupLedger: Sendable {
    private struct Pending: Sendable {
        let firstSeen: Date
        var lastAsked: Date?
        var emptyAnswers = 0
        var failures = 0
    }

    let policy: TitleLookupPolicy
    private var pending: [String: Pending] = [:]
    private var settled: BoundedIDSet

    init(policy: TitleLookupPolicy) {
        self.policy = policy
        settled = BoundedIDSet(limit: policy.limit)
    }

    var trackedCount: Int { pending.count }
    var settledCount: Int { settled.count }

    /// Whether the asking ended for `id`.
    func isSettled(_ id: String) -> Bool { settled.contains(id) }

    /// The `candidates` to look up now, sorted. Records the first sight of new ids; settles those past their window.
    mutating func due(_ candidates: Set<String>, now: Date) -> [String] {
        var ids: [String] = []
        var added: Set<String> = []
        for id in candidates.sorted() where !settled.contains(id) {
            let entry = pending[id] ?? Pending(firstSeen: now)
            if pending[id] == nil {
                // No room without evicting an id of this call: this one waits for a later call.
                guard track(id, entry, keeping: added) else { continue }
                added.insert(id)
            }
            guard now.timeIntervalSince(entry.firstSeen) <= policy.window else {
                settle(id)
                continue
            }
            if let last = entry.lastAsked, now.timeIntervalSince(last) < policy.minimumInterval { continue }
            ids.append(id)
        }
        return ids
    }

    /// The lookup answered without a title (a null name, an empty title, no row yet): asked again later, up to the cap.
    mutating func answeredEmpty(_ id: String, at now: Date) {
        guard var entry = pending[id] else { return }
        entry.lastAsked = now
        entry.emptyAnswers += 1
        pending[id] = entry
        if let cap = policy.maxEmptyAnswers, entry.emptyAnswers >= cap { settle(id) }
    }

    /// The exchange broke before an answer: counted apart from empty answers, up to its own cap.
    mutating func failed(_ id: String, at now: Date) {
        guard var entry = pending[id] else { return }
        entry.lastAsked = now
        entry.failures += 1
        pending[id] = entry
        if let cap = policy.maxFailures, entry.failures >= cap { settle(id) }
    }

    /// The asking ends for `id`: a title came, or an answer that will not change.
    mutating func settle(_ id: String) {
        pending[id] = nil
        settled.insert(id)
    }

    /// Tracks `id`, evicting the first seen id not in `keeping` (the ids added by this call) when over the limit;
    /// false, and `id` not tracked, when only ids of this call could go.
    private mutating func track(_ id: String, _ entry: Pending, keeping added: Set<String>) -> Bool {
        if pending.count >= policy.limit {
            guard let oldest = pending.filter({ !added.contains($0.key) })
                .min(by: { $0.value.firstSeen < $1.value.firstSeen })?.key else { return false }
            pending[oldest] = nil
        }
        pending[id] = entry
        return true
    }
}
