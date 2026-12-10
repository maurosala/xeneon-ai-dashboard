import Foundation

/// Runs a shell command, or an executable directly with its argument array (no shell), with a hard deadline and
/// returns whatever it wrote to stdout; stderr goes to `/dev/null`.
/// The command gets its own process group; on timeout the whole group gets SIGTERM, then SIGKILL,
/// so no grandchild outlives the deadline. The wait, the read and the write each run on a `DedicatedThread`.
/// Never throws: launch failures yield empty output.
/// The caller must ignore `SIGPIPE` (a command that exits without reading stdin would otherwise kill the caller).
enum ShellCommandRunner {
    private typealias K = ClaudeIntegrationKeys
    private static let readChunkSize = 64 * 1024
    private static let nullDevice = "/dev/null"

    /// `/bin/sh -c command`.
    static func run(_ command: String, stdin: Data, environment: [String: String],
                    timeout: TimeInterval, killGrace: TimeInterval) -> Data {
        run(executable: K.shellPath, arguments: [K.shellCommandFlag, command], stdin: stdin, environment: environment,
            timeout: timeout, killGrace: killGrace)
    }

    /// `executable` with `arguments` as they are: no shell parses, splits or expands them.
    static func run(executable: String, arguments: [String], stdin: Data, environment: [String: String],
                    timeout: TimeInterval, killGrace: TimeInterval) -> Data {
        guard let child = spawn(executable, arguments: arguments, environment: environment) else { return Data() }

        let finished = DispatchSemaphore(value: 0)
        DedicatedThread.run {
            var status: Int32 = 0
            while waitpid(child.pid, &status, 0) < 0, errno == EINTR {}
            finished.signal()
        }
        let collected = OutputBuffer()
        let drained = DispatchSemaphore(value: 0)
        DedicatedThread.run {
            collected.drain(child.stdout, chunkSize: readChunkSize)
            drained.signal()
        }
        DedicatedThread.run {
            writeAll(stdin, to: child.stdin)   // a command may legitimately ignore stdin: EPIPE is fine
            close(child.stdin)
        }

        if finished.wait(timeout: .now() + timeout) == .timedOut {
            killpg(child.pid, SIGTERM)
            _ = finished.wait(timeout: .now() + killGrace)
            killpg(child.pid, SIGKILL)   // members ignoring SIGTERM; ESRCH when the group is already gone
        }
        // Background children may keep the pipe open: take what arrived within the grace period.
        _ = drained.wait(timeout: .now() + killGrace)
        return collected.data
    }

    private struct Child {
        let pid: pid_t
        let stdin: Int32
        let stdout: Int32
    }

    /// `executable` in a new process group (pgid = pid), with only stdin/stdout/stderr inherited.
    private static func spawn(_ executable: String, arguments extra: [String], environment: [String: String]) -> Child? {
        var input: [Int32] = [-1, -1], output: [Int32] = [-1, -1]
        guard pipe(&input) == 0 else { return nil }
        guard pipe(&output) == 0 else {
            input.forEach { close($0) }
            return nil
        }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, input[0], STDIN_FILENO)
        posix_spawn_file_actions_adddup2(&actions, output[1], STDOUT_FILENO)
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, nullDevice, O_WRONLY, 0)

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT))
        posix_spawnattr_setpgroup(&attributes, 0)

        let arguments = [executable] + extra
        let variables = environment.map { "\($0.key)=\($0.value)" }
        var pid: pid_t = 0
        let result = withCStringArray(arguments) { argv in
            withCStringArray(variables) { envp in posix_spawn(&pid, executable, &actions, &attributes, argv, envp) }
        }
        close(input[0])
        close(output[1])
        guard result == 0 else {
            close(input[1])
            close(output[0])
            return nil
        }
        return Child(pid: pid, stdin: input[1], stdout: output[0])
    }

    private static func withCStringArray<T>(_ strings: [String], _ body: ([UnsafeMutablePointer<CChar>?]) -> T) -> T {
        let pointers = strings.map { strdup($0) } + [nil]
        defer { pointers.forEach { free($0) } }
        return body(pointers)
    }

    private static func writeAll(_ data: Data, to fd: Int32) {
        data.withUnsafeBytes { buffer in
            guard var cursor = buffer.baseAddress else { return }
            var remaining = buffer.count
            while remaining > 0 {
                let written = write(fd, cursor, remaining)
                if written < 0, errno == EINTR { continue }
                guard written > 0 else { return }
                cursor += written
                remaining -= written
            }
        }
    }
}
