import Foundation

/// The relay's side of the request-text socket: one `RequestText` JSON object per connection, then close.
///
/// - The whole send (connect and write) ends by `timeout`: a non-blocking socket waits with `poll`, so an app that
///   accepts and never reads cannot hold the relay.
/// - `SO_NOSIGPIPE`: a peer that closes early is a failed send, never a signal.
/// - Never throws and never logs: no listener, a stale file, a slow peer, a path over the limit or a message over
///   `AppConstants.requestTextMessageLimit` all give false. The text is then simply lost; the app falls back.
public enum RequestTextSender {
    @discardableResult
    public static func send(
        _ text: RequestText, to socket: URL, timeout: TimeInterval = AppConstants.requestSendTimeout
    ) -> Bool {
        let deadline = ContinuousClock.now + .seconds(timeout)
        guard let message = RequestTextWire.encoded(text), message.count <= AppConstants.requestTextMessageLimit,
              let address = UnixDomainSocket.address(of: socket),
              let fd = UnixDomainSocket.make()
        else { return false }
        defer { close(fd) }
        return UnixDomainSocket.connect(fd, to: address, until: deadline) && write(message, to: fd, until: deadline)
    }

    private static func write(_ message: Data, to fd: Int32, until deadline: ContinuousClock.Instant) -> Bool {
        message.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return false }
            var offset = 0
            while offset < bytes.count {
                let written = Darwin.write(fd, base + offset, bytes.count - offset)
                if written > 0 {
                    offset += written
                } else if written < 0, errno == EAGAIN {
                    guard UnixDomainSocket.wait(fd, for: POLLOUT, until: deadline) else { return false }
                } else if written < 0, errno == EINTR {
                    continue
                } else {
                    return false
                }
            }
            return true
        }
    }
}

/// The socket's wire format, shared by both ends: `RequestText` as JSON, dates as seconds since 1970.
enum RequestTextWire {
    static func encoded(_ text: RequestText) -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try? encoder.encode(text)
    }

    static func decoded(_ message: Data) -> RequestText? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(RequestText.self, from: message)
    }
}
