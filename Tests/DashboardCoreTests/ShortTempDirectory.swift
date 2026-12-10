import Foundation

/// A fresh directory under `/tmp`, short enough for a Unix socket path (`sun_path` holds 103 bytes), removed with
/// everything in it when the value goes away. `FileManager.temporaryDirectory` is too long for that.
final class ShortTempDirectory {
    private static let template = "/tmp/edr-XXXXXX"

    let url: URL

    init() throws {
        var template = Array(Self.template.utf8CString)
        let path = template.withUnsafeMutableBufferPointer { mkdtemp($0.baseAddress).map { String(cString: $0) } }
        guard let path else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        url = URL(fileURLWithPath: path, isDirectory: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}
