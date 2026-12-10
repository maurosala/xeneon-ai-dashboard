import Foundation

/// One connection accepted by `RequestTextListener`: its bytes are read until the peer closes, the message passes
/// `limit` or `timeout` runs out. Only a message the peer closed within both reaches `onMessage`; anything else is
/// dropped silently.
///
/// `@unchecked Sendable`: `buffer` and `isFinished` are touched only on `queue` (both sources fire there); `cancel()`
/// only cancels the sources, which is safe from any thread. The descriptor is closed exactly once, by the read
/// source's cancel handler, after which `onClose` runs.
final class RequestTextClient: @unchecked Sendable {
    private let fd: Int32
    private let limit: Int
    private let reader: any DispatchSourceRead
    private let timer: any DispatchSourceTimer
    private let onMessage: @Sendable (Data) -> Void
    private var buffer = Data()
    private var isFinished = false

    init(
        fd: Int32, queue: DispatchQueue, limit: Int, timeout: TimeInterval,
        onMessage: @escaping @Sendable (Data) -> Void, onClose: @escaping @Sendable () -> Void
    ) {
        self.fd = fd
        self.limit = limit
        self.onMessage = onMessage
        reader = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + timeout)
        reader.setCancelHandler {
            close(fd)
            onClose()
        }
    }

    /// The handlers hold the client until it finishes: at the latest when the timer fires.
    func start() {
        reader.setEventHandler { self.readAvailable() }
        timer.setEventHandler { self.finish(with: nil) }
        reader.resume()
        timer.resume()
    }

    /// Ends the connection without a message; any thread.
    func cancel() {
        timer.cancel()
        reader.cancel()
    }

    private func readAvailable() {
        var chunk = [UInt8](repeating: 0, count: AppConstants.requestSocketReadChunk)
        while !isFinished {
            let count = chunk.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if count > 0 {
                buffer.append(contentsOf: chunk[..<count])
                if buffer.count > limit { finish(with: nil) }
            } else if count == 0 {
                finish(with: buffer)
            } else if errno == EINTR {
                continue
            } else {
                if errno != EAGAIN { finish(with: nil) }
                return
            }
        }
    }

    private func finish(with message: Data?) {
        guard !isFinished else { return }
        isFinished = true
        cancel()
        buffer = Data()
        if let message { onMessage(message) }
    }
}
