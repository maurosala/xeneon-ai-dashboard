import Foundation
import Synchronization

/// What a finished (or killed) child process left behind.
public struct ProcessResult: Equatable, Sendable {
    /// Exit status; `ProcessRunner.launchFailureStatus` when the process could not start or did not exit.
    public let status: Int32
    public let stdout: Data
    public let stderr: Data
    /// The deadline passed: the process group got SIGTERM, then SIGKILL.
    public let timedOut: Bool
    /// stdout or stderr went past the output limit and was cut.
    public let truncated: Bool

    public init(status: Int32, stdout: Data, stderr: Data, timedOut: Bool, truncated: Bool) {
        self.status = status
        self.stdout = stdout
        self.stderr = stderr
        self.timedOut = timedOut
        self.truncated = truncated
    }
}

/// Runs an executable (no shell: an explicit path and argument array) with a deadline and an output cap.
///
/// - The blocking work happens on a `DedicatedThread`, never on the cooperative pool or GCD's capped pool; the caller
///   just awaits.
/// - stdout and stderr are separate pipes, each read on its own thread, so a full pipe cannot deadlock the child.
/// - On timeout the process group gets SIGTERM, then SIGKILL after `AppConstants.credentialReadKillGrace`.
/// - Each stream keeps at most `outputLimit` bytes; anything after is read and dropped, and `truncated` is set.
/// - Cancelling the awaiting task stops the process group like a timeout (SIGTERM, grace, SIGKILL) and returns a
///   `timedOut` result, so a cancelled run leaves no child behind.
/// - Never throws: a launch failure gives `launchFailureStatus` with the reason in `stderr`.
public enum ProcessRunner {
    public static let launchFailureStatus: Int32 = -1
    static let readChunkSize = 64 * 1024

    public static func run(executable: URL, arguments: [String], timeout: TimeInterval, outputLimit: Int) async -> ProcessResult {
        let cancellation = Cancellation()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DedicatedThread.run {
                    continuation.resume(returning: runBlocking(
                        executable, arguments, timeout: timeout, outputLimit: outputLimit, cancellation: cancellation
                    ))
                }
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    /// Wakes the blocked runner thread when the awaiting task is cancelled (the child's exit signals it too).
    private final class Cancellation: Sendable {
        private let requested = Mutex(false)
        let wake = DispatchSemaphore(value: 0)

        var isRequested: Bool { requested.withLock { $0 } }

        func cancel() {
            requested.withLock { $0 = true }
            wake.signal()
        }
    }

    private static func runBlocking(
        _ executable: URL, _ arguments: [String], timeout: TimeInterval, outputLimit: Int, cancellation: Cancellation
    ) -> ProcessResult {
        guard let stdoutPipe = ClosingOnExecPipe(), let stderrPipe = ClosingOnExecPipe() else {
            return failure("pipe: errno \(errno)")
        }
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle(fileDescriptor: stdoutPipe.writeEnd, closeOnDealloc: false)
        process.standardError = FileHandle(fileDescriptor: stderrPipe.writeEnd, closeOnDealloc: false)
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            exited.signal()
            cancellation.wake.signal()
        }

        do {
            try process.run()
        } catch {
            stdoutPipe.closeAll()
            stderrPipe.closeAll()
            return failure(ErrorText.short(error))
        }
        stdoutPipe.closeWriteEnd()
        stderrPipe.closeWriteEnd()

        let stdout = OutputBuffer(limit: outputLimit), stderr = OutputBuffer(limit: outputLimit)
        let drained = DispatchGroup()
        for (buffer, fd) in [(stdout, stdoutPipe.readEnd), (stderr, stderrPipe.readEnd)] {
            drained.enter()
            DedicatedThread.run {
                buffer.drain(fd, chunkSize: readChunkSize)
                drained.leave()
            }
        }

        // Woken by the exit, the deadline or a cancellation; a cancelled run is stopped like a timed-out one.
        let woken = cancellation.wake.wait(timeout: .now() + timeout) == .success
        let timedOut = !woken || (cancellation.isRequested && process.isRunning)
        if timedOut { stop(process, exited: exited) }
        // A grandchild may keep a pipe open: take what arrived within the grace period.
        _ = drained.wait(timeout: .now() + AppConstants.credentialReadKillGrace)

        return ProcessResult(
            status: process.isRunning ? launchFailureStatus : process.terminationStatus,
            stdout: stdout.data, stderr: stderr.data, timedOut: timedOut,
            truncated: stdout.truncated || stderr.truncated
        )
    }

    /// SIGTERM to the whole process group, then SIGKILL to it after the grace period, like `ShellCommandRunner`:
    /// `Process` makes the child a group leader (pgid == pid), so no grandchild outlives the deadline holding the pipes.
    /// SIGKILL goes to the group even when the child has exited, for members that ignored SIGTERM.
    private static func stop(_ process: Process, exited: DispatchSemaphore) {
        let pid = process.processIdentifier
        send(SIGTERM, toGroupOf: pid, process: process)
        let hasExited = exited.wait(timeout: .now() + AppConstants.credentialReadKillGrace) == .success
        send(SIGKILL, toGroupOf: pid, process: process)
        if !hasExited { _ = exited.wait(timeout: .now() + AppConstants.credentialReadKillGrace) }
    }

    /// The group first; the pid alone only while the child still runs (a reaped pid may belong to someone else).
    /// ESRCH from the group means no member is left: harmless.
    static func send(_ signal: Int32, toGroupOf pid: pid_t, process: Process) {
        if kill(-pid, signal) != 0, process.isRunning { kill(pid, signal) }
    }

    private static func failure(_ reason: String) -> ProcessResult {
        ProcessResult(status: launchFailureStatus, stdout: Data(), stderr: Data(reason.utf8), timedOut: false, truncated: false)
    }
}

/// A pipe whose ends are close-on-exec, so no other child spawned meanwhile inherits them and holds the pipe open.
/// The child still gets its end: `Process` dup2s it onto stdin/stdout/stderr, which clears the flag on the copy.
struct ClosingOnExecPipe {
    let readEnd: Int32
    let writeEnd: Int32

    init?() {
        var fds: [Int32] = [-1, -1]
        guard pipe(&fds) == 0 else { return nil }
        for fd in fds { _ = fcntl(fd, F_SETFD, FD_CLOEXEC) }
        readEnd = fds[0]
        writeEnd = fds[1]
    }

    func closeReadEnd() {
        close(readEnd)
    }

    func closeWriteEnd() {
        close(writeEnd)
    }

    func closeAll() {
        close(readEnd)
        close(writeEnd)
    }
}
