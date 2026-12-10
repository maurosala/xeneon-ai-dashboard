import Foundation
import Synchronization
import Testing
@testable import DashboardCore

/// Holds every worker thread `DispatchQueue.global()` will create (64 on macOS) with blocked items, as a busy test
/// run or a busy Mac can: a new item then waits for one of them to come free. Each blocker gives up after
/// `holdLimit` on its own, so a failing test holds the pool for that long at most.
private final class DispatchPoolSaturator: Sendable {
    static let holdLimit: TimeInterval = 3
    /// A blocker that does not start within this long means the pool is full.
    private static let startProbe: TimeInterval = 0.3
    private static let maxBlockers = 256

    private let started = DispatchSemaphore(value: 0)
    private let release = DispatchSemaphore(value: 0)
    private let blockers = Mutex(0)
    private let gaveUp = Mutex(false)

    /// Whether a blocker reached `holdLimit`: the pool was freed by the clock, not by `releaseAll()`.
    var hasGivenUp: Bool { gaveUp.withLock { $0 } }

    /// Adds blockers until one waits for a thread; the waiting one starts as soon as another is released.
    func saturate() {
        for _ in 0..<Self.maxBlockers {
            blockers.withLock { $0 += 1 }
            DispatchQueue.global().async {
                self.started.signal()
                if self.release.wait(timeout: .now() + Self.holdLimit) == .timedOut { self.gaveUp.withLock { $0 = true } }
            }
            if started.wait(timeout: .now() + Self.startProbe) == .timedOut { return }
        }
    }

    func releaseAll() {
        let count = blockers.withLock { count in
            defer { count = 0 }
            return count
        }
        for _ in 0..<count { release.signal() }
    }
}

/// The CI failure behind these tests: with the pool full, `ProcessRunner`'s pipe drains, queued on it, started after
/// the grace period, and the output came back empty. Each test saturates the pool, so they run one at a time.
@Suite(.serialized) struct SaturatedDispatchPoolTests {
    /// Runs `body` while the pool is full, then frees it. The flag tells whether the pool was still full when `body`
    /// returned: when it is false, `body` only finished because the blockers gave up.
    private func whilePoolIsFull<T>(_ body: () async throws -> T) async rethrows -> (T, Bool) {
        let pool = DispatchPoolSaturator()
        defer { pool.releaseAll() }
        pool.saturate()
        let value = try await body()
        return (value, !pool.hasGivenUp)
    }

    @Test func processRunnerCapturesOutput() async {
        let (result, finishedWhileFull) = await whilePoolIsFull {
            await ProcessRunner.run(
                executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", "printf out; printf err >&2; exit 3"],
                timeout: 5, outputLimit: 1024
            )
        }

        #expect(finishedWhileFull)
        #expect(result.status == 3)
        #expect(String(decoding: result.stdout, as: UTF8.self) == "out")
        #expect(String(decoding: result.stderr, as: UTF8.self) == "err")
    }

    @Test func shellCommandRunnerCapturesOutput() async {
        let (output, finishedWhileFull) = await whilePoolIsFull {
            ShellCommandRunner.run("printf out", stdin: Data(), environment: [:], timeout: 5, killGrace: 0.2)
        }

        #expect(finishedWhileFull)
        #expect(String(decoding: output, as: UTF8.self) == "out")
    }

    @Test func codexConnectionReportsTheExit() async throws {
        let fake = try FakeAppServer("exitMidRequest")
        defer { fake.cleanUp() }
        let connection = fake.connection()
        let (outcome, finishedWhileFull) = await whilePoolIsFull { () async -> CodexAppServerError? in
            do throws(CodexAppServerError) {
                try await connection.start()
                _ = try await connection.request("test/a", params: nil)
                return nil
            } catch {
                return error
            }
        }
        await connection.close()

        #expect(finishedWhileFull)
        #expect(outcome == .processExited(3))
    }
}
