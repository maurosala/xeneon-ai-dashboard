import Foundation
import Synchronization

/// Runs a shell command with a hard deadline and returns whatever it wrote to stdout.
/// Never throws: launch failures yield empty output. The caller must ignore `SIGPIPE`
/// (a command that exits without reading stdin would otherwise kill the caller).
enum ShellCommandRunner {
    private typealias K = ClaudeIntegrationKeys
    private static let readChunkSize = 64 * 1024

    static func run(_ command: String, stdin: Data, timeout: TimeInterval, killGrace: TimeInterval) -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: K.shellPath)
        process.arguments = [K.shellCommandFlag, command]
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do { try process.run() } catch { return Data() }

        let collected = OutputBuffer()
        let drained = DispatchSemaphore(value: 0)
        let reader = output.fileHandleForReading
        DispatchQueue.global().async {
            collected.drain(reader, chunkSize: readChunkSize)
            drained.signal()
        }
        let writer = input.fileHandleForWriting
        DispatchQueue.global().async {
            try? writer.write(contentsOf: stdin)   // a command may legitimately ignore stdin
            try? writer.close()
        }

        if finished.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            if finished.wait(timeout: .now() + killGrace) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        // Background children may keep the pipe open: take what arrived within the grace period.
        _ = drained.wait(timeout: .now() + killGrace)
        return collected.data
    }
}

private final class OutputBuffer: Sendable {
    private let storage = Mutex(Data())

    var data: Data { storage.withLock { $0 } }

    func drain(_ handle: FileHandle, chunkSize: Int) {
        while let chunk = try? handle.read(upToCount: chunkSize), !chunk.isEmpty {
            storage.withLock { $0.append(chunk) }
        }
    }
}
