import Foundation

/// Finds the log files under a source folder, with their size read during enumeration (no file is opened).
enum SourceFileScanner {
    struct File {
        let url: URL
        let size: UInt64
        let identity: String
        let modifiedNS: Int64

        init(url: URL, descriptor: Int32? = nil) throws {
            var info = stat()
            let result = descriptor.map { fstat($0, &info) } ?? stat(url.path, &info)
            guard result == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            self.url = url
            size = UInt64(info.st_size)
            modifiedNS = Int64(info.st_mtimespec.tv_sec) &* 1_000_000_000 &+ Int64(info.st_mtimespec.tv_nsec)
            identity = "\(info.st_dev):\(info.st_ino):\(info.st_birthtimespec.tv_sec):\(info.st_birthtimespec.tv_nsec)"
        }
    }

    private static let keys: [URLResourceKey] = [.isRegularFileKey]

    /// Regular files under `root` (recursively, hidden files skipped) accepted by `include`.
    /// A missing `root` yields no files and no errors; enumeration errors are returned, not thrown.
    static func files(under root: URL, where include: (URL) -> Bool) -> (files: [File], errors: [String]) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue
        else { return ([], []) }

        var errors: [String] = []
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { url, error in
                errors.append("\(url.path): \(error.localizedDescription)")
                return true
            }
        ) else { return ([], ["\(root.path): cannot be enumerated"]) }

        var files: [File] = []
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: Set(keys))
            guard values?.isRegularFile == true, include(url) else { continue }
            do { files.append(try File(url: url)) }
            catch let error as POSIXError where error.code == .ENOENT { continue }
            catch { errors.append("\(url.path): \(error.localizedDescription)") }
        }
        return (files, errors)
    }

    /// Size of a single file, or nil when it cannot be read.
    static func size(of url: URL) -> UInt64? {
        try? File(url: url).size
    }
}
