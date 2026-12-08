/// Failure of the agent integration file operations (install/uninstall, setup/teardown, hook log).
public enum IntegrationError: Error, Equatable, CustomStringConvertible, Sendable {
    /// The settings file exists but is not a JSON object: never overwritten.
    case invalidSettings(path: String)
    /// The file no longer holds the content the reviewed change was planned from: nothing written.
    case changedSinceReview(path: String)
    /// A POSIX call failed; `code` is `errno`.
    case fileOperation(operation: String, path: String, code: Int32)

    public var description: String {
        switch self {
        case .invalidSettings(let path):
            return "\(path) is not a JSON object; left untouched"
        case .changedSinceReview(let path):
            return "\(path) changed after the diff was shown; left untouched, run the command again"
        case .fileOperation(let operation, let path, let code):
            return "\(operation) failed for \(path): errno \(code)"
        }
    }
}

/// Something the user should know after an integration command that still succeeded.
public enum IntegrationWarning: Equatable, CustomStringConvertible, Sendable {
    /// Neither `original-statusline.json` nor the settings backup told which status line to put back.
    case statusLineNotRestored(backupPath: String)

    public var description: String {
        switch self {
        case .statusLineNotRestored(let backupPath):
            return "warning: original status line unknown (saved copy and \(backupPath) unreadable): "
                + "statusLine removed, set it again in settings.json if you had one"
        }
    }
}
