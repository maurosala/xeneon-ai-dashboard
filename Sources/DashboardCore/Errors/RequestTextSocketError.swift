/// Why the app's request-text socket could not be opened. Never carries request text: an operation and an errno.
public enum RequestTextSocketError: Error, Equatable, CustomStringConvertible, Sendable {
    /// The socket path is longer than `AppConstants.unixSocketPathLimit` bytes: no listener, the relay skips the send.
    case pathTooLong
    /// Another listener (a second app instance) answers on the path: it is left untouched.
    case inUse
    /// A POSIX call failed; `code` is `errno`.
    case system(operation: String, code: Int32)

    public var description: String {
        switch self {
        case .pathTooLong:
            return "request socket path longer than \(AppConstants.unixSocketPathLimit) bytes"
        case .inUse:
            return "request socket already in use by another instance"
        case .system(let operation, let code):
            return "request socket \(operation) failed: errno \(code)"
        }
    }
}
