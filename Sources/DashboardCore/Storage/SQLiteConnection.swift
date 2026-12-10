import Foundation
import SQLite3

/// Value bound to a prepared statement parameter.
enum SQLValue {
    case int(Int64)
    case real(Double)
    case text(String)
}

/// Thin wrapper over a sqlite3 handle. Not thread-safe: the owner must serialize access.
final class SQLiteConnection {
    private var handle: OpaquePointer?

    init(path: String) throws {
        try open(path, flags: SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, busyTimeout: UsageStoreSQL.busyTimeoutMilliseconds)
    }

    /// A read-only connection to a `file:` URI (its query, such as `?mode=ro`, says how): never writes, never creates
    /// the database.
    init(readOnlyURI uri: String, busyTimeout: Int32) throws {
        try open(uri, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, busyTimeout: busyTimeout)
    }

    private func open(_ filename: String, flags: Int32, busyTimeout: Int32) throws {
        guard sqlite3_open_v2(filename, &handle, flags, nil) == SQLITE_OK else {
            let error = Self.error(of: handle, fallbackCode: SQLITE_CANTOPEN)
            sqlite3_close(handle)
            handle = nil
            throw error
        }
        sqlite3_busy_timeout(handle, busyTimeout)
    }

    deinit { sqlite3_close(handle) }

    /// Runs one or more statements without parameters.
    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw lastError() }
    }

    /// Prepares `sql`, binds `parameters`, steps to completion and maps every row.
    func query<T>(_ sql: String, _ parameters: [SQLValue] = [], row: (Row) -> T) throws -> [T] {
        let statement = try prepare(sql)
        try statement.bind(parameters)
        var results: [T] = []
        while try statement.step() { results.append(row(Row(statement: statement.pointer))) }
        return results
    }

    /// Prepares `sql` once and runs it for each parameter set (used for batch inserts).
    func run(_ sql: String, batch: [[SQLValue]]) throws {
        let statement = try prepare(sql)
        for parameters in batch {
            try statement.bind(parameters)
            _ = try statement.step()
            try statement.reset()
        }
    }

    func run(_ sql: String, _ parameters: [SQLValue]) throws {
        try run(sql, batch: [parameters])
    }

    /// Runs `body` inside BEGIN/COMMIT; rolls back and rethrows on failure.
    func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute(UsageStoreSQL.begin)
        do {
            let result = try body()
            try execute(UsageStoreSQL.commit)
            return result
        } catch {
            try? execute(UsageStoreSQL.rollback)
            throw error
        }
    }

    private func prepare(_ sql: String) throws -> Statement {
        var pointer: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &pointer, nil) == SQLITE_OK, let pointer else {
            sqlite3_finalize(pointer)
            throw lastError()
        }
        return Statement(pointer: pointer, connection: self)
    }

    fileprivate func lastError() -> UsageStoreError {
        Self.error(of: handle, fallbackCode: SQLITE_ERROR)
    }

    private static func error(of handle: OpaquePointer?, fallbackCode: Int32) -> UsageStoreError {
        guard let handle else { return UsageStoreError(message: "no database handle", code: fallbackCode) }
        return UsageStoreError(message: String(cString: sqlite3_errmsg(handle)), code: sqlite3_extended_errcode(handle))
    }

    /// Column accessors for the current result row.
    struct Row {
        fileprivate let statement: OpaquePointer

        func int(_ column: Int32) -> Int64 { sqlite3_column_int64(statement, column) }
        func real(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
        func text(_ column: Int32) -> String {
            sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
        }
    }

    private final class Statement {
        let pointer: OpaquePointer
        private unowned let connection: SQLiteConnection
        private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

        init(pointer: OpaquePointer, connection: SQLiteConnection) {
            self.pointer = pointer
            self.connection = connection
        }

        deinit { sqlite3_finalize(pointer) }

        func bind(_ parameters: [SQLValue]) throws {
            for (offset, value) in parameters.enumerated() {
                let index = Int32(offset + 1)
                let code: Int32
                switch value {
                case .int(let number): code = sqlite3_bind_int64(pointer, index, number)
                case .real(let number): code = sqlite3_bind_double(pointer, index, number)
                case .text(let string): code = sqlite3_bind_text(pointer, index, string, -1, Self.transient)
                }
                guard code == SQLITE_OK else { throw connection.lastError() }
            }
        }

        /// Returns true when a row is available, false when done.
        func step() throws -> Bool {
            switch sqlite3_step(pointer) {
            case SQLITE_ROW: return true
            case SQLITE_DONE: return false
            default: throw connection.lastError()
            }
        }

        func reset() throws {
            guard sqlite3_reset(pointer) == SQLITE_OK, sqlite3_clear_bindings(pointer) == SQLITE_OK else {
                throw connection.lastError()
            }
        }
    }
}
