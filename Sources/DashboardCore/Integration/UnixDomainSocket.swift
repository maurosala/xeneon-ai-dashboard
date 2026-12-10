import Foundation

/// POSIX plumbing shared by `RequestTextSender` and `RequestTextListener`: `AF_UNIX` stream sockets that never raise
/// SIGPIPE, never leak into a child process (`FD_CLOEXEC`) and never block (`O_NONBLOCK`).
enum UnixDomainSocket {
    /// The identity of a file: the listener removes its socket file only while the path still names this one.
    struct FileIdentity: Equatable, Sendable {
        let device: dev_t
        let inode: ino_t
    }

    /// The address of `url`, or nil when its path is empty or longer than `AppConstants.unixSocketPathLimit` bytes.
    static func address(of url: URL) -> sockaddr_un? {
        let bytes = url.withUnsafeFileSystemRepresentation { path in
            path.map { Array(UnsafeRawBufferPointer(start: $0, count: strlen($0))) } ?? []
        }
        guard !bytes.isEmpty, bytes.count <= AppConstants.unixSocketPathLimit else { return nil }
        var address = sockaddr_un()
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return address
    }

    /// A new stream socket, already `configure`d; nil (with `errno` set) on failure.
    static func make() -> Int32? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        guard configure(fd) else {
            let code = errno
            close(fd)
            errno = code
            return nil
        }
        return fd
    }

    /// Close-on-exec, non-blocking, no SIGPIPE. False (with `errno` set) when a call failed.
    static func configure(_ fd: Int32) -> Bool {
        var enabled: Int32 = 1
        return configureDescriptor(fd)
            && setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &enabled, socklen_t(MemoryLayout<Int32>.size)) == 0
    }

    /// Close-on-exec and non-blocking only: for a socket that is only read from.
    static func configureDescriptor(_ fd: Int32) -> Bool {
        let flags = fcntl(fd, F_GETFL)
        return fcntl(fd, F_SETFD, FD_CLOEXEC) == 0 && flags >= 0 && fcntl(fd, F_SETFL, flags | O_NONBLOCK) == 0
    }

    static func bind(_ fd: Int32, to address: sockaddr_un) -> Int32 {
        withSocketAddress(address) { Darwin.bind(fd, $0, $1) }
    }

    static func connect(_ fd: Int32, to address: sockaddr_un) -> Int32 {
        withSocketAddress(address) { Darwin.connect(fd, $0, $1) }
    }

    /// Connects a non-blocking socket, waiting for the handshake until `deadline`. True once connected.
    static func connect(_ fd: Int32, to address: sockaddr_un, until deadline: ContinuousClock.Instant) -> Bool {
        if connect(fd, to: address) == 0 { return true }
        guard errno == EINPROGRESS, wait(fd, for: POLLOUT, until: deadline) else { return false }
        var failure: Int32 = 0
        var length = socklen_t(MemoryLayout<Int32>.size)
        return getsockopt(fd, SOL_SOCKET, SO_ERROR, &failure, &length) == 0 && failure == 0
    }

    /// Waits until `fd` is ready for `events` or `deadline` has passed. True when ready.
    static func wait(_ fd: Int32, for events: Int32, until deadline: ContinuousClock.Instant) -> Bool {
        var request = pollfd(fd: fd, events: Int16(events), revents: 0)
        while true {
            let remaining = ContinuousClock.now.duration(to: deadline)
            guard remaining > .zero else { return false }
            let result = poll(&request, 1, milliseconds(remaining))
            if result > 0 { return true }
            if result < 0, errno != EINTR { return false }
        }
    }

    /// The identity of the file at `url`, without following a link; nil when there is none.
    static func identity(at url: URL) -> (identity: FileIdentity, isSocket: Bool)? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        return (FileIdentity(device: info.st_dev, inode: info.st_ino), info.st_mode & S_IFMT == S_IFSOCK)
    }

    private static func withSocketAddress<Result>(
        _ address: sockaddr_un, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Result
    ) -> Result {
        withUnsafePointer(to: address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    /// `remaining`, rounded up to whole milliseconds, so a wait never ends before the deadline.
    private static func milliseconds(_ remaining: Duration) -> Int32 {
        let (seconds, attoseconds) = remaining.components
        let attosecondsPerMillisecond: Int64 = 1_000_000_000_000_000
        let total = seconds * Int64(AppConstants.millisecondsPerSecond)
            + (attoseconds + attosecondsPerMillisecond - 1) / attosecondsPerMillisecond
        return Int32(clamping: total)
    }
}
