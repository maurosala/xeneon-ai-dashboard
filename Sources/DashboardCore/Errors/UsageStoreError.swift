/// Failure reported by the SQLite usage store, carrying the `sqlite3_errmsg` text.
public struct UsageStoreError: Error, Equatable, CustomStringConvertible, Sendable {
    public let message: String
    public let code: Int32

    public init(message: String, code: Int32) {
        self.message = message
        self.code = code
    }

    public var description: String { "UsageStore error \(code): \(message)" }
}
