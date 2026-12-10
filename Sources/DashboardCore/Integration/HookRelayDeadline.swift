import Foundation
import Synchronization

/// The bytes a `hook` call prints, written at most once: by the relay once stdin is read, or by its deadline when
/// stdin never ends. The claim is atomic, so neither side ever waits on the other.
public final class HookRelayResponse: Sendable {
    private let body: Data
    private let isClaimed = Atomic(false)

    public init(body: Data) {
        self.body = body
    }

    /// Writes the body to stdout, unless it was already written (or is being written).
    public func writeOnce() {
        guard isClaimed.compareExchange(expected: false, desired: true, ordering: .sequentiallyConsistent).exchanged
        else { return }
        try? FileHandle.standardOutput.write(contentsOf: body)
    }
}

/// Every `hook` call ends by `AppConstants.hookRelayDeadline` after it started: async Claude hooks get no timeout
/// from Claude, and an agent that never closes stdin must not keep a relay alive.
public enum HookRelayDeadline {
    /// Arms a one-shot timer on a queue of its own (the main thread may be blocked reading stdin). When it fires, the
    /// response is written if it was not yet, and the process exits 0 at once (`_exit`). Keep the returned timer alive
    /// until the relay is done.
    public static func arm(
        response: HookRelayResponse, after deadline: TimeInterval = AppConstants.hookRelayDeadline
    ) -> any DispatchSourceTimer {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: AppConstants.hookRelayDeadlineQueueLabel))
        timer.schedule(deadline: .now() + deadline)
        timer.setEventHandler {
            response.writeOnce()
            _exit(EXIT_SUCCESS)
        }
        timer.resume()
        return timer
    }
}
