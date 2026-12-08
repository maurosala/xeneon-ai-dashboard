/// Failure of the Claude Code integration file operations (install/uninstall, hook log).
public enum IntegrationError: Error, Equatable, CustomStringConvertible, Sendable {
    /// The settings file exists but is not a JSON object: never overwritten.
    case invalidSettings(path: String)
    /// A POSIX call failed; `code` is `errno`.
    case fileOperation(operation: String, path: String, code: Int32)

    public var description: String {
        switch self {
        case .invalidSettings(let path):
            return "\(path) is not a JSON object; left untouched"
        case .fileOperation(let operation, let path, let code):
            return "\(operation) failed for \(path): errno \(code)"
        }
    }
}
