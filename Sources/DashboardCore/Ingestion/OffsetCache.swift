import Foundation

/// File offsets read once from the store and kept in memory; every change is written through to the store first.
/// Assumes it is the only writer of offsets in that store (one `IngestionService` per archive).
struct OffsetCache {
    private let store: UsageStore
    private var offsets: [String: UInt64]?

    init(store: UsageStore) {
        self.store = store
    }

    mutating func offset(for path: String) throws -> UInt64 {
        try loaded()[path] ?? 0
    }

    mutating func setOffset(_ offset: UInt64, for path: String) throws {
        _ = try loaded()
        try store.setOffset(offset, for: path)
        offsets?[path] = offset
    }

    private mutating func loaded() throws -> [String: UInt64] {
        if let offsets { return offsets }
        let all = try store.allOffsets()
        offsets = all
        return all
    }
}
