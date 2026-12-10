import Foundation

/// The data dir that holds the request socket (`SourcePaths.requestSocket`): the socket's privacy relies on it being
/// owner-only. The hook relay may have created it with the default mode, so the app makes it `0700` before the
/// listener binds. Only that directory changes, never what is inside it, and never through a symlink.
public enum RequestSocketDirectory {
    /// Creates `directory` (and any missing parent) when it is missing, then sets it to
    /// `AppConstants.requestSocketDirectoryPermissions` unless it already has them. The directory is opened once with
    /// `O_NOFOLLOW`, then checked and changed through that descriptor (`fstat`, `fchmod`): no symlink, no race between
    /// the check and the change.
    /// - Throws: `.system(operation:code:)`: the call that failed and its errno, never a path. `open` / `ELOOP`: the
    ///   path is a symlink; `open` / `ENOTDIR`: not a directory; `owner` / `EPERM`: another user owns it.
    public static func makeOwnerOnly(_ directory: URL) throws(RequestTextSocketError) {
        try create(directory)
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw .system(operation: SocketOperation.open, code: errno) }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0 else { throw .system(operation: SocketOperation.fstat, code: errno) }
        guard info.st_uid == geteuid() else { throw .system(operation: SocketOperation.owner, code: EPERM) }
        let permissions = AppConstants.requestSocketDirectoryPermissions
        guard info.st_mode & AppConstants.permissionBits != permissions else { return }
        guard fchmod(fd, permissions) == 0 else { throw .system(operation: SocketOperation.fchmod, code: errno) }
    }

    /// `mkdir` owner-only; an existing path is checked by the caller. Missing parents are created with the default mode.
    private static func create(_ directory: URL) throws(RequestTextSocketError) {
        guard mkdir(directory.path, AppConstants.requestSocketDirectoryPermissions) != 0 else { return }
        let code = errno
        switch code {
        case EEXIST:
            return
        case ENOENT:
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            } catch {
                throw .system(operation: SocketOperation.mkdir, code: posixCode(of: error))
            }
        default:
            throw .system(operation: SocketOperation.mkdir, code: code)
        }
    }

    /// The errno behind a `FileManager` error (its underlying POSIX error); `EIO` when it names none.
    private static func posixCode(of error: any Error) -> Int32 {
        if let posix = error as? POSIXError { return posix.code.rawValue }
        guard let underlying = (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError,
              underlying.domain == NSPOSIXErrorDomain else { return EIO }
        return Int32(underlying.code)
    }
}
