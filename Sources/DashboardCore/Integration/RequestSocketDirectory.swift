import Foundation

/// The data dir that holds the request socket (`SourcePaths.requestSocket`): the socket's privacy relies on it being
/// owner-only. The hook relay may have created it with the default mode, so the app makes it `0700` before the
/// listener binds. Only that directory changes, never what is inside it.
public enum RequestSocketDirectory {
    /// Creates `directory` (and any missing parent) when it is missing, then sets it to
    /// `AppConstants.requestSocketDirectoryPermissions` unless it already has them.
    /// - Throws: `.system(operation:code:)`: the call that failed and its errno (`stat` / `ENOTDIR` for a path that
    ///   is not a directory, `stat` / `EPERM` for one another user owns). Never a path.
    public static func makeOwnerOnly(_ directory: URL) throws(RequestTextSocketError) {
        let path = directory.path
        try create(directory)
        var info = stat()
        guard stat(path, &info) == 0 else { throw .system(operation: SocketOperation.stat, code: errno) }
        guard info.st_mode & S_IFMT == S_IFDIR else { throw .system(operation: SocketOperation.stat, code: ENOTDIR) }
        guard info.st_uid == geteuid() else { throw .system(operation: SocketOperation.stat, code: EPERM) }
        let permissions = AppConstants.requestSocketDirectoryPermissions
        guard info.st_mode & AppConstants.permissionBits != permissions else { return }
        guard chmod(path, permissions) == 0 else { throw .system(operation: SocketOperation.chmod, code: errno) }
    }

    /// `mkdir` owner-only; an existing path is checked by the caller. Missing parents are created with the default mode.
    private static func create(_ directory: URL) throws(RequestTextSocketError) {
        let permissions = AppConstants.requestSocketDirectoryPermissions
        guard mkdir(directory.path, permissions) != 0 else { return }
        let code = errno
        switch code {
        case EEXIST:
            return
        case ENOENT:
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            } catch {
                throw .system(operation: SocketOperation.mkdir, code: ENOENT)
            }
        default:
            throw .system(operation: SocketOperation.mkdir, code: code)
        }
    }
}
