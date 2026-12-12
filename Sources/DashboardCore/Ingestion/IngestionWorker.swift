import Foundation

/// Runs `IngestionService` passes on a serial GCD queue of its own, off the cooperative pool and off the engine
/// actor: while a pass runs (the very first one reads the whole history, a minute or more) the engine keeps serving
/// `claude agents` reads, limits and rebuilds. Passes run one at a time, in the order asked.
///
/// `@unchecked Sendable`: the non-Sendable service is touched only on `queue`.
final class IngestionWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: AppConstants.ingestionQueueLabel)
    private let service: IngestionService
    /// Test seam: called on the queue right before each pass.
    private let willRunPass: (@Sendable () -> Void)?

    init(service: IngestionService, willRunPass: (@Sendable () -> Void)? = nil) {
        self.service = service
        self.willRunPass = willRunPass
    }

    func run(_ scope: IngestionScope) async -> IngestionPassResult {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                willRunPass?()
                let events = Result { try service.ingest(scope) }
                continuation.resume(returning: IngestionPassResult(
                    events: events, errors: service.lastErrors, changes: service.lastChanges,
                    latestHookEvents: service.latestHookEvents
                ))
            }
        }
    }
}
