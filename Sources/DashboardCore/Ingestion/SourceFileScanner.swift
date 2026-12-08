import Foundation

/// Finds the log files under a source folder, with their size read during enumeration (no file is opened).
enum SourceFileScanner {
    struct File {
        let url: URL
        /// nil when the size could not be read: the file is then read without the unchanged-size shortcut.
        let size: UInt64?
    }

    private static let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]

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
            files.append(File(url: url, size: values?.fileSize.map(UInt64.init)))
        }
        return (files, errors)
    }

    /// Size of a single file, or nil when it cannot be read.
    static func size(of url: URL) -> UInt64? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(UInt64.init)
    }
}
