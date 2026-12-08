import Foundation

/// Cuts a byte stream into `\n`-terminated lines (without the `\n`). A partial tail waits for the next chunk; empty
/// lines are skipped. A line longer than `limit` gives `.lineTooLong` once and is dropped up to its newline.
struct LineSplitter {
    private static let newline = UInt8(ascii: "\n")

    private let limit: Int
    private var pending = Data()
    /// Inside an oversized line already reported: bytes are dropped until its newline.
    private var isDiscarding = false

    init(limit: Int) {
        self.limit = limit
    }

    mutating func append(_ chunk: Data) -> [Result<Data, CodexAppServerError>] {
        var results: [Result<Data, CodexAppServerError>] = []
        var rest = chunk[...]
        while let newline = rest.firstIndex(of: Self.newline) {
            let piece = rest[rest.startIndex..<newline]
            rest = rest[rest.index(after: newline)...]
            if isDiscarding {
                isDiscarding = false
                pending.removeAll()
                continue
            }
            if pending.count + piece.count > limit {
                results.append(.failure(.lineTooLong))
            } else if !pending.isEmpty || !piece.isEmpty {
                results.append(.success(pending + piece))
            }
            pending.removeAll()
        }
        guard !isDiscarding else { return results }
        if pending.count + rest.count > limit {
            results.append(.failure(.lineTooLong))
            pending.removeAll()
            isDiscarding = true
        } else {
            pending.append(contentsOf: rest)
        }
        return results
    }
}
