import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// The relay's socket: `RequestTextSender` against `RequestTextListener` (and raw sockets playing a broken peer), all
/// in a `ShortTempDirectory` that is removed afterwards.
@Suite struct RequestTextSocketTests {
    private let directory: ShortTempDirectory
    private let socket: URL

    init() throws {
        directory = try ShortTempDirectory()
        socket = directory.url.appendingPathComponent(AppConstants.requestSocketFileName)
    }

    private static let sample = RequestText(
        provider: .claude, sessionId: "s1", observedAt: Date(timeIntervalSince1970: 1_800_000_000), kind: .question,
        toolName: "AskUserQuestion",
        questions: [RequestQuestion(header: "DB", question: "Which one?", options: ["A", "B"], multiSelect: true)])

    private func listener(at url: URL? = nil, into inbox: Inbox) -> RequestTextListener {
        RequestTextListener(socket: url ?? socket) { inbox.add($0) }
    }

    @Test func roundTripDeliversOneText() async throws {
        let inbox = Inbox()
        let listener = listener(into: inbox)
        try listener.start()
        defer { listener.stop() }

        #expect(RequestTextSender.send(Self.sample, to: socket))
        #expect(await inbox.wait(for: 1) == [Self.sample])
    }

    @Test func noListenerReturnsFalseFast() throws {
        let missing = Date()
        #expect(!RequestTextSender.send(Self.sample, to: socket))
        #expect(Date().timeIntervalSince(missing) < 0.5)

        try TestUnixSocket.makeStaleFile(at: socket)
        let stale = Date()
        #expect(!RequestTextSender.send(Self.sample, to: socket))
        #expect(Date().timeIntervalSince(stale) < 0.5)
    }

    /// The message must outgrow the socket buffers, else the kernel takes it whole and the send succeeds unread.
    @Test func listenerThatNeverReadsTimesOut() throws {
        let silent = try SilentListener(at: socket)
        defer { silent.close() }
        let large = RequestText(
            provider: .claude, sessionId: "s1", observedAt: Date(), kind: .plan,
            text: String(repeating: "x", count: AppConstants.requestTextMessageLimit - 1024))

        let start = Date()
        #expect(!RequestTextSender.send(large, to: socket))
        let elapsed = Date().timeIntervalSince(start)
        #expect(elapsed >= AppConstants.requestSendTimeout - 0.05)   // it gave up on the deadline, not on an error
        #expect(elapsed < 0.5)
    }

    @Test func oversizedAndMalformedMessagesAreDropped() async throws {
        let inbox = Inbox()
        let listener = listener(into: inbox)
        try listener.start()
        defer { listener.stop() }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let oversized = RequestText(
            provider: .claude, sessionId: "s1", observedAt: Date(), kind: .plan,
            text: String(repeating: "x", count: AppConstants.requestTextMessageLimit))
        let oversizedData = try encoder.encode(oversized)
        #expect(oversizedData.count > AppConstants.requestTextMessageLimit)
        try TestUnixSocket.deliver(oversizedData, to: socket)
        try TestUnixSocket.deliver(Data("not json".utf8), to: socket)
        try TestUnixSocket.deliver(Data(#"{"provider":"claude"}"#.utf8), to: socket)
        #expect(!RequestTextSender.send(oversized, to: socket))  // the sender refuses it too

        #expect(RequestTextSender.send(Self.sample, to: socket))
        #expect(await inbox.wait(for: 1) == [Self.sample])
        try await Task.sleep(for: .milliseconds(600))  // past the listener's read deadline
        #expect(inbox.all == [Self.sample])
    }

    @Test func pathTooLongIsReported() throws {
        let prefix = directory.url.path + "/"
        let longest = directory.url.appendingPathComponent(
            String(repeating: "a", count: AppConstants.unixSocketPathLimit - prefix.utf8.count))
        let tooLong = directory.url.appendingPathComponent(
            String(repeating: "a", count: AppConstants.unixSocketPathLimit - prefix.utf8.count + 1))
        #expect(longest.path.utf8.count == AppConstants.unixSocketPathLimit)

        let fits = RequestTextListener(socket: longest) { _ in }
        try fits.start()
        fits.stop()

        let refused = RequestTextListener(socket: tooLong) { _ in }
        #expect(throws: RequestTextSocketError.pathTooLong) { try refused.start() }
        #expect(!FileManager.default.fileExists(atPath: tooLong.path))
        #expect(!RequestTextSender.send(Self.sample, to: tooLong))
    }

    @Test func staleSocketFileIsReplaced() async throws {
        try TestUnixSocket.makeStaleFile(at: socket)
        let inbox = Inbox()
        let listener = listener(into: inbox)
        try listener.start()
        defer { listener.stop() }

        #expect(RequestTextSender.send(Self.sample, to: socket))
        #expect(await inbox.wait(for: 1) == [Self.sample])
    }

    @Test func liveSocketIsNotStolen() async throws {
        let first = Inbox(), second = Inbox()
        let running = listener(into: first)
        try running.start()
        defer { running.stop() }
        let before = try TestUnixSocket.identity(of: socket)

        let late = listener(into: second)
        #expect(throws: RequestTextSocketError.inUse) { try late.start() }
        late.stop()

        #expect(try TestUnixSocket.identity(of: socket) == before)
        #expect(RequestTextSender.send(Self.sample, to: socket))
        #expect(await first.wait(for: 1) == [Self.sample])
        #expect(second.all.isEmpty)
    }

    /// A second instance that has bound but not yet called `listen` refuses connections for a moment: the probe
    /// retries, so that file is never taken for stale. The peer starts listening during the first pause between
    /// probes, so probe 2 is sure to find it listening.
    @Test func socketBoundButNotYetListeningIsNotStolen() throws {
        let peer = try TestUnixSocket.bound(at: socket)
        defer { Darwin.close(peer) }
        let before = try TestUnixSocket.identity(of: socket)
        let pauses = Mutex(0)
        let late = RequestTextListener(socket: socket, probePause: { _ in
            let isFirst = pauses.withLock { count in
                count += 1
                return count == 1
            }
            if isFirst { listen(peer, 8) }
        }, onRequest: { _ in })

        #expect(throws: RequestTextSocketError.inUse) { try late.start() }
        late.stop()
        #expect(pauses.withLock { $0 } == 1)
        #expect(try TestUnixSocket.identity(of: socket) == before)
    }

    /// Two `start()` calls at once: one binds, the others return without touching the path (no self-takeover).
    @Test func concurrentStartBindsOnce() async throws {
        let inbox = Inbox()
        let listener = listener(into: inbox)
        defer { listener.stop() }
        let failures = Mutex<[RequestTextSocketError]>([])
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            do throws(RequestTextSocketError) { try listener.start() } catch {
                failures.withLock { $0.append(error) }
            }
        }

        #expect(failures.withLock { $0 }.isEmpty)
        #expect(RequestTextSender.send(Self.sample, to: socket))
        #expect(await inbox.wait(for: 1) == [Self.sample])
        listener.stop()
        #expect(!FileManager.default.fileExists(atPath: socket.path))
    }

    @Test func descriptorExhaustionPausesAccepting() {
        for code in [EMFILE, ENFILE, ENOBUFS] {
            #expect(RequestTextListener.pausesAccepting(afterAcceptError: code), "errno \(code)")
        }
        for code in [EAGAIN, EINTR, ECONNABORTED, EBADF] {
            #expect(!RequestTextListener.pausesAccepting(afterAcceptError: code), "errno \(code)")
        }
    }

    @Test func stopRemovesOnlyItsOwnSocket() async throws {
        let own = listener(into: Inbox())
        try own.start()
        own.stop()
        #expect(!FileManager.default.fileExists(atPath: socket.path))
        #expect(!RequestTextSender.send(Self.sample, to: socket))

        // A listener whose file was replaced (another instance took over a path it thought stale) leaves it alone.
        let replaced = listener(into: Inbox())
        try replaced.start()
        try FileManager.default.removeItem(at: socket)
        let inbox = Inbox()
        let successor = listener(into: inbox)
        try successor.start()
        defer { successor.stop() }
        replaced.stop()

        #expect(FileManager.default.fileExists(atPath: socket.path))
        #expect(RequestTextSender.send(Self.sample, to: socket))
        #expect(await inbox.wait(for: 1) == [Self.sample])
    }

    @Test func socketIsOwnerOnly() throws {
        let listener = listener(into: Inbox())
        try listener.start()
        defer { listener.stop() }

        var info = stat()
        #expect(lstat(socket.path, &info) == 0)
        #expect(info.st_mode & S_IFMT == S_IFSOCK)
        #expect(info.st_mode & 0o777 == 0o600)
    }
}

/// Texts a listener delivered, collected across its queue.
final class Inbox: Sendable {
    private let items = Mutex<[RequestText]>([])

    func add(_ text: RequestText) { items.withLock { $0.append(text) } }

    var all: [RequestText] { items.withLock { $0 } }

    /// The texts once there are at least `count`, or whatever arrived within `timeout`.
    func wait(for count: Int, timeout: TimeInterval = 2) async -> [RequestText] {
        let deadline = Date().addingTimeInterval(timeout)
        while all.count < count, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        return all
    }
}

/// Raw POSIX sockets for the peers the real types must cope with. Independent of the code under test.
enum TestUnixSocket {
    struct Identity: Equatable {
        let device: dev_t
        let inode: ino_t
    }

    static func identity(of url: URL) throws -> Identity {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw POSIXError(.ENOENT) }
        return Identity(device: info.st_dev, inode: info.st_ino)
    }

    /// A bound, listening socket; the caller closes it.
    static func listening(at url: URL) throws -> Int32 {
        let fd = try bound(at: url)
        guard listen(fd, 8) == 0 else { Darwin.close(fd); throw POSIXError(.EIO) }
        return fd
    }

    /// A socket file nobody listens on any more, as a crashed app leaves it.
    static func makeStaleFile(at url: URL) throws {
        Darwin.close(try bound(at: url))
    }

    /// Connects, writes every byte (the peer may close early), closes.
    static func deliver(_ data: Data, to url: URL) throws {
        let fd = try socketDescriptor()
        defer { Darwin.close(fd) }
        var address = try address(of: url)
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { throw POSIXError(.ECONNREFUSED) }
        _ = data.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    }

    /// A bound socket that does not listen yet; the caller closes it.
    static func bound(at url: URL) throws -> Int32 {
        let fd = try socketDescriptor()
        var address = try address(of: url)
        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0 else { Darwin.close(fd); throw POSIXError(.EADDRINUSE) }
        return fd
    }

    private static func socketDescriptor() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.EMFILE) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        return fd
    }

    private static func address(of url: URL) throws -> sockaddr_un {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(url.path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return address
    }
}

/// A peer that accepts every connection and never reads from it.
final class SilentListener: Sendable {
    private let descriptor: Int32
    private let isClosed = Mutex(false)
    private let finished = DispatchSemaphore(value: 0)

    init(at url: URL) throws {
        descriptor = try TestUnixSocket.listening(at: url)
        Thread { [self] in acceptAndHold() }.start()
    }

    private func acceptAndHold() {
        var accepted: [Int32] = []
        var poller = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
        while !isClosed.withLock({ $0 }) {
            if poll(&poller, 1, 20) > 0 {
                let client = accept(descriptor, nil, nil)
                if client >= 0 { accepted.append(client) }
            }
        }
        accepted.forEach { Darwin.close($0) }
        finished.signal()
    }

    func close() {
        isClosed.withLock { $0 = true }
        finished.wait()
        Darwin.close(descriptor)
    }
}
