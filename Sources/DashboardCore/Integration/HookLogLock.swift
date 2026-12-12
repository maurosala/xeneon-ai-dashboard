import Foundation

/// A separate inode shared by hook writers and the reader that renames the log.
enum HookLogLock {
    /// Returns nil for a contended nonblocking lock. Closing the descriptor releases the lock, including on process exit.
    static func withLock<T>(for log: URL, operation: Int32, _ body: () throws -> T) throws -> T? {
        let path = log.path + ".lock"
        let descriptor = open(path, O_WRONLY | O_CREAT | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw IntegrationError.fileOperation(operation: "open", path: path, code: errno) }
        defer { close(descriptor) }
        while flock(descriptor, operation) != 0 {
            let code = errno
            if code == EINTR { continue }
            if code == EWOULDBLOCK, operation & LOCK_NB != 0 { return nil }
            throw IntegrationError.fileOperation(operation: "flock", path: path, code: code)
        }
        return try body()
    }
}
