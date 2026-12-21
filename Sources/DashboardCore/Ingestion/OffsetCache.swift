import Foundation

struct FileCursor {
    let offset: UInt64
    /// Empty for legacy offsets and after rotation.
    let identity: String
    var modifiedNS: Int64 = 0

    func position(in file: SourceFileScanner.File) -> UInt64 {
        guard identity.isEmpty || identity == file.identity, offset <= file.size else { return 0 }
        // An append advances size. At EOF a new mtime can indicate an in-place rewrite.
        if offset == file.size && modifiedNS != 0 && modifiedNS != file.modifiedNS { return 0 }
        return offset
    }
}

/// One writer per archive. Persist the offset and file identity together before updating memory.
struct OffsetCache {
    private let store: UsageStore
    private var cursors: [String: FileCursor]?

    init(store: UsageStore) { self.store = store }

    mutating func cursor(for path: String) throws -> FileCursor {
        if cursors == nil { cursors = try store.cursors() }
        return cursors?[path] ?? FileCursor(offset: 0, identity: "")
    }

    mutating func setOffset(_ offset: UInt64, for path: String, identity: String = "", modifiedNS: Int64 = 0) throws {
        let cursor = FileCursor(offset: offset, identity: identity, modifiedNS: modifiedNS)
        try store.setCursor(cursor, for: path)
        cursors?[path] = cursor
    }
}
