import Foundation
import Synchronization

/// Collects what a child process writes to one pipe, keeping at most `limit` bytes. Reading goes on past the limit
/// (the bytes are dropped), so a chatty child never blocks on a full pipe; `truncated` tells that bytes were dropped.
final class OutputBuffer: Sendable {
    private struct Content {
        var data = Data()
        var truncated = false
    }

    private let limit: Int
    private let storage = Mutex(Content())

    init(limit: Int = .max) {
        self.limit = limit
    }

    var data: Data { storage.withLock { $0.data } }
    var truncated: Bool { storage.withLock { $0.truncated } }

    /// Reads until EOF or error, then closes `fd`.
    func drain(_ fd: Int32, chunkSize: Int) {
        var chunk = [UInt8](repeating: 0, count: chunkSize)
        while true {
            let count = read(fd, &chunk, chunkSize)
            if count < 0, errno == EINTR { continue }
            guard count > 0 else { break }
            append(chunk[0..<count])
        }
        close(fd)
    }

    private func append(_ bytes: ArraySlice<UInt8>) {
        storage.withLock { content in
            let room = max(limit - content.data.count, 0)
            content.data.append(contentsOf: bytes.prefix(room))
            if bytes.count > room { content.truncated = true }
        }
    }
}
