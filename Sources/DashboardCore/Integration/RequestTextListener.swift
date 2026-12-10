import Foundation
import Synchronization

/// The app's side of the request-text socket (`<dataDir>/requests.sock`): it takes one `RequestText` per connection
/// from the hook relay and hands it to `onRequest`. The text stays in memory: nothing here writes or logs it.
///
/// - `start()` binds the path owner-only (`0600`). A path that still answers is another instance's: `.inUse`, left
///   untouched. A path that refuses is a stale file from a crash: removed and bound again.
/// - Each client must have this process's uid (`getpeereid`) and must send its message and close within
///   `AppConstants.requestReadTimeout`, in at most `AppConstants.requestTextMessageLimit` bytes, as valid JSON.
///   Anything else is dropped silently.
/// - Accepting and reading happen on a private serial queue, never on the caller's thread; `onRequest` runs there.
/// - `stop()` cancels the accept loop and every client (each descriptor is closed by its source's cancel handler),
///   and removes the socket file only while the path still names the file it bound. Deinit stops too.
public final class RequestTextListener: Sendable {
    private struct State {
        var acceptor: (any DispatchSourceRead)?
        /// A `start()` is binding: another one returns at once.
        var isStarting = false
        /// The acceptor is suspended after an `accept` that ran out of descriptors (`pauseAccepting`).
        var isAcceptorPaused = false
        var bound: UnixDomainSocket.FileIdentity?
        var clients: [Int: RequestTextClient] = [:]
        var lastClientID = 0
    }

    private let socket: URL
    private let onRequest: @Sendable (RequestText) -> Void
    private let probePause: @Sendable (TimeInterval) -> Void
    private let queue = DispatchQueue(label: AppConstants.requestSocketQueueLabel)
    private let state = Mutex(State())

    public convenience init(socket: URL, onRequest: @escaping @Sendable (RequestText) -> Void) {
        self.init(socket: socket, probePause: { Thread.sleep(forTimeInterval: $0) }, onRequest: onRequest)
    }

    /// `probePause` waits between two stale probes (`AppConstants.requestSocketProbeInterval`); tests inject it.
    init(
        socket: URL, probePause: @escaping @Sendable (TimeInterval) -> Void,
        onRequest: @escaping @Sendable (RequestText) -> Void
    ) {
        self.socket = socket
        self.probePause = probePause
        self.onRequest = onRequest
    }

    deinit { stop() }

    /// Binds and starts accepting. Does nothing when already started, or while another `start()` is binding.
    public func start() throws(RequestTextSocketError) {
        guard let address = UnixDomainSocket.address(of: socket) else { throw .pathTooLong }
        let isReserved = state.withLock { state in
            guard state.acceptor == nil, !state.isStarting else { return false }
            state.isStarting = true
            return true
        }
        guard isReserved else { return }
        defer { state.withLock { $0.isStarting = false } }
        let fd = try listeningSocket(at: address)
        guard let bound = UnixDomainSocket.identity(at: socket)?.identity else {
            let code = errno
            close(fd)
            unlink(socket.path)
            throw .system(operation: SocketOperation.lstat, code: code)
        }
        let acceptor = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        acceptor.setEventHandler { [weak self] in self?.acceptPending(on: fd) }
        acceptor.setCancelHandler { close(fd) }
        state.withLock {
            $0.acceptor = acceptor
            $0.bound = bound
        }
        acceptor.resume()
    }

    public func stop() {
        // `lastClientID` survives, so a client of this run closing late never removes one of a later run.
        let (acceptor, isPaused, bound, clients) = state.withLock { state in
            defer {
                (state.acceptor, state.isAcceptorPaused, state.bound, state.clients) = (nil, false, nil, [:])
            }
            return (state.acceptor, state.isAcceptorPaused, state.bound, Array(state.clients.values))
        }
        if let bound, UnixDomainSocket.identity(at: socket)?.identity == bound {
            unlink(socket.path)
        }
        acceptor?.cancel()
        if isPaused { acceptor?.resume() }   // a suspended source runs no cancel handler and must not be released
        clients.forEach { $0.cancel() }
    }

    // MARK: binding

    /// A bound, owner-only, listening socket. Throws `.inUse` when a live listener holds the path.
    private func listeningSocket(at address: sockaddr_un) throws(RequestTextSocketError) -> Int32 {
        guard let fd = UnixDomainSocket.make() else { throw .system(operation: SocketOperation.socket, code: errno) }
        do throws(RequestTextSocketError) {
            try bind(fd, to: address)
        } catch {
            close(fd)
            throw error
        }
        let failure: (operation: String, code: Int32)?
        if chmod(socket.path, AppConstants.requestSocketPermissions) != 0 {
            failure = (SocketOperation.chmod, errno)
        } else if listen(fd, AppConstants.requestSocketBacklog) != 0 {
            failure = (SocketOperation.listen, errno)
        } else {
            failure = nil
        }
        guard let failure else { return fd }
        close(fd)
        unlink(socket.path)
        throw .system(operation: failure.operation, code: failure.code)
    }

    /// Binds, taking over a stale socket file once; a live one is `.inUse`.
    private func bind(_ fd: Int32, to address: sockaddr_un) throws(RequestTextSocketError) {
        if UnixDomainSocket.bind(fd, to: address) == 0 { return }
        guard errno == EADDRINUSE else { throw .system(operation: SocketOperation.bind, code: errno) }
        guard UnixDomainSocket.identity(at: socket)?.isSocket == true else {
            throw .system(operation: SocketOperation.bind, code: EADDRINUSE)   // not a socket: never removed
        }
        try requireStale(address)
        guard unlink(socket.path) == 0 || errno == ENOENT else {
            throw .system(operation: SocketOperation.unlink, code: errno)
        }
        guard UnixDomainSocket.bind(fd, to: address) == 0 else {
            throw .system(operation: SocketOperation.bind, code: errno)
        }
    }

    /// Throws `.inUse` when something accepts a connection on the path; returns when it refused every one of
    /// `AppConstants.requestSocketProbeAttempts` probes (stale). Blocks up to the pauses between probes.
    private func requireStale(_ address: sockaddr_un) throws(RequestTextSocketError) {
        for attempt in 1...AppConstants.requestSocketProbeAttempts {
            if attempt > 1 { probePause(AppConstants.requestSocketProbeInterval) }
            try probe(address)
        }
    }

    /// One probe: throws `.inUse` when it connects, returns when refused.
    private func probe(_ address: sockaddr_un) throws(RequestTextSocketError) {
        guard let probe = UnixDomainSocket.make() else { throw .system(operation: SocketOperation.socket, code: errno) }
        defer { close(probe) }
        if UnixDomainSocket.connect(probe, to: address) == 0 || errno == EINPROGRESS { throw .inUse }
        guard errno == ECONNREFUSED || errno == ENOENT else {
            throw .system(operation: SocketOperation.connect, code: errno)
        }
    }

    // MARK: clients (on `queue`)

    private func acceptPending(on listener: Int32) {
        while true {
            let fd = accept(listener, nil, nil)
            if fd < 0 {
                if errno == EINTR || errno == ECONNABORTED { continue }
                if Self.pausesAccepting(afterAcceptError: errno) { pauseAccepting() }
                return   // EAGAIN: none left; anything else: try again at the next event
            }
            // Never written to, so no SO_NOSIGPIPE (it fails with EINVAL once the peer has already closed).
            guard UnixDomainSocket.configureDescriptor(fd), Self.isOwnUser(fd) else {
                close(fd)
                continue
            }
            admit(fd)
        }
    }

    /// Suspends the acceptor (a level-triggered source would fire again at once) and resumes it after
    /// `AppConstants.requestAcceptPause`, only if the listener is still running and still paused. Suspend and resume
    /// happen under the lock with `isAcceptorPaused`, so they always pair up with `stop()`'s resume.
    private func pauseAccepting() {
        let isPausing = state.withLock { state in
            guard let acceptor = state.acceptor, !state.isAcceptorPaused else { return false }
            state.isAcceptorPaused = true
            acceptor.suspend()
            return true
        }
        guard isPausing else { return }
        queue.asyncAfter(deadline: .now() + AppConstants.requestAcceptPause) { [weak self] in
            self?.state.withLock { state in
                guard state.isAcceptorPaused, let acceptor = state.acceptor else { return }
                state.isAcceptorPaused = false
                acceptor.resume()
            }
        }
    }

    /// True when `accept` failed for lack of descriptors or buffers: retrying at once would only spin.
    static func pausesAccepting(afterAcceptError code: Int32) -> Bool {
        AppConstants.requestAcceptPauseErrors.contains(code)
    }

    private static func isOwnUser(_ fd: Int32) -> Bool {
        var uid = uid_t()
        var gid = gid_t()
        return getpeereid(fd, &uid, &gid) == 0 && uid == geteuid()
    }

    private func admit(_ fd: Int32) {
        let onRequest = onRequest
        let id = state.withLock { state in
            state.lastClientID += 1
            return state.lastClientID
        }
        let client = RequestTextClient(
            fd: fd, queue: queue, limit: AppConstants.requestTextMessageLimit, timeout: AppConstants.requestReadTimeout,
            onMessage: { message in RequestTextWire.decoded(message).map(onRequest) },
            onClose: { [weak self] in self?.state.withLock { _ = $0.clients.removeValue(forKey: id) } })
        client.start()   // resumed before anyone may cancel it: a never-resumed source must not be released
        let isRunning = state.withLock { state in
            guard state.acceptor != nil else { return false }
            state.clients[id] = client
            return true
        }
        if !isRunning { client.cancel() }
    }
}
