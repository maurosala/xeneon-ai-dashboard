import Foundation

/// Runs a subprocess's blocking work (a wait for its exit, a pipe read loop) on a thread of its own.
///
/// `DispatchQueue.global()` caps its worker threads (64 on macOS): once other work blocks them all, a new item waits
/// for one to come free. A pipe drain queued there could start only after the caller had given the output up for
/// lost; a thread of its own starts at once, however busy the pool is.
enum DedicatedThread {
    static func run(_ work: @escaping @Sendable () -> Void) {
        let thread = Thread(block: work)
        thread.name = AppConstants.subprocessThreadName
        thread.start()
    }
}
