import Foundation

/// One agent configuration file holding a JSON object: reading, planning a change, a one-time backup and
/// atomic writes. A file that is not a UTF-8 JSON object is never overwritten.
struct JSONConfigFile {
    typealias Object = [String: Any]
    private static let writingOptions: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    private static let trailingNewline = Data("\n".utf8)

    let url: URL
    let backup: URL

    var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    /// The file's object; `[:]` when there is no file.
    func readObject() throws -> Object {
        try object(from: readData())
    }

    /// Plans `edit` of the current object. Nil when the result serialises like the current object (or there is
    /// no file and nothing to write). `deletesWhen` decides when the edited object means "delete the file"; a
    /// symlinked file is never deleted (its target would survive the link): the edited object is written through it.
    func plan(target: Provider, deletesWhen shouldDelete: (Object) -> Bool = { _ in false },
              edit: (Object) throws -> Object) throws -> ConfigChange? {
        let data = try readData()
        let before = try data.map(text(of:))
        let current = try object(from: data)
        let edited = try edit(current)
        let after = try Self.serialized(edited)
        let normalized = try Self.serialized(current)
        guard after != normalized else { return nil }
        let deletes = shouldDelete(edited) && !isSymlink
        // The diff of a write starts from the normalized text; `before` stays raw for `apply`'s byte check.
        return ConfigChange(target: target, path: url.path, before: before,
                            after: deletes ? nil : String(decoding: after, as: UTF8.self), backupPath: backup.path,
                            diffBase: deletes || before == nil ? before : String(decoding: normalized, as: UTF8.self))
    }

    /// Writes `change` only if the file still holds `change.before` byte for byte (and, for a deletion, is still
    /// not a symlink). `beforeWriting` gets that object after the backup and before the write (`[:]` when there is no file).
    func apply(_ change: ConfigChange, beforeWriting: (Object) throws -> Void = { _ in }) throws {
        let data = try readData()
        guard change.path == url.path, data == change.before.map({ Data($0.utf8) }), change.after != nil || !isSymlink else {
            throw IntegrationError.changedSinceReview(path: change.path)
        }
        try backUpOnce()
        try beforeWriting(object(from: data))
        if let after = change.after {
            try write(Data(after.utf8))
        } else if data != nil {
            try FileManager.default.removeItem(at: url)   // a regular file: symlinks are never deleted (see `plan`)
        }
    }

    /// Copies the file's content (through a symlink) to `backup`, unless there is no file or already a backup.
    func backUpOnce() throws {
        let fileManager = FileManager.default
        guard exists, !fileManager.fileExists(atPath: backup.path) else { return }
        try fileManager.copyItem(at: url.resolvingSymlinksInPath(), to: backup)
    }

    func write(_ object: Object) throws {
        try write(Self.serialized(object))
    }

    // MARK: - Helpers

    /// Pretty, sorted and newline-terminated, so a diff against the next write stays small.
    static func serialized(_ object: Object) throws -> Data {
        var data = try JSONSerialization.data(withJSONObject: object, options: writingOptions)
        data.append(trailingNewline)
        return data
    }

    /// The path itself is a symbolic link (lstat, not following it).
    private var isSymlink: Bool {
        let type = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
        return type == .typeSymbolicLink
    }

    private func readData() throws -> Data? {
        guard exists else { return nil }
        return try Data(contentsOf: url)
    }

    private func object(from data: Data?) throws -> Object {
        guard let data else { return [:] }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? Object else {
            throw IntegrationError.invalidSettings(path: url.path)
        }
        return object
    }

    /// `before` is compared byte for byte at apply time, so it must round-trip exactly.
    private func text(of data: Data) throws -> String {
        guard let text = String(data: data, encoding: .utf8) else { throw IntegrationError.invalidSettings(path: url.path) }
        return text
    }

    /// Writes through a symlinked file (dotfile setups) and keeps the existing permissions.
    private func write(_ data: Data) throws {
        let fileManager = FileManager.default
        let target = url.resolvingSymlinksInPath()
        let permissions = (try? fileManager.attributesOfItem(atPath: target.path))?[.posixPermissions]
        try fileManager.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: target, options: .atomic)
        if let permissions {
            try fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: target.path)
        }
    }
}
