/// A planned edit of one agent configuration file, shown to the user as a diff before it is applied.
public struct ConfigChange: Equatable, Sendable {
    public let target: Provider
    public let path: String
    /// The file's text when planned, byte for byte (`apply` checks it); nil when the file did not exist.
    public let before: String?
    /// The text to write; nil deletes the file.
    public let after: String?
    public let backupPath: String
    /// The text the shown diff starts from: `before` re-serialized the way `after` is, so a file we did not write
    /// (`"k": v` spacing, other indent) shows only the real change. `before` itself for a deletion or a new file.
    public let diffBase: String?

    /// `diffBase` nil means `before`.
    public init(target: Provider, path: String, before: String?, after: String?, backupPath: String, diffBase: String? = nil) {
        self.target = target
        self.path = path
        self.before = before
        self.after = after
        self.backupPath = backupPath
        self.diffBase = diffBase ?? before
    }

    /// Writing `after` also changes the formatting of lines the diff does not show.
    public var isReformatted: Bool { after != nil && diffBase != before }

    /// What `setup` / `teardown` show before asking: the reformatting note when needed, then the unified diff.
    public var review: String {
        let diff = ConfigDiff.unified(before: diffBase, after: after, path: path)
        return isReformatted ? SetupCopy.reformatNote + "\n" + diff : diff
    }
}

/// `setup` / `teardown` of one agent: plans never write; `apply` writes only a change the file still matches.
public protocol AgentIntegrationInstaller {
    var target: Provider { get }
    /// Nil when the dashboard hooks are already in place.
    func planSetup(hookBinary: String) throws -> ConfigChange?
    /// Nil when there is nothing of ours to remove (or no file).
    func planTeardown() throws -> ConfigChange?
    /// Throws `IntegrationError.changedSinceReview` unless the file still holds `change.before` byte for byte.
    /// Backs the file up once (when it exists and no backup does), then writes atomically, keeping a symlink
    /// and the file's permissions.
    func apply(_ change: ConfigChange) throws
}
