import Foundation
import Synchronization
import Testing
@testable import DashboardCore

private final class Recorder<Element: Sendable>: Sendable {
    private let items = Mutex<[Element]>([])

    func append(_ item: Element) { items.withLock { $0.append(item) } }
    var all: [Element] { items.withLock { $0 } }
}

/// The mode the next fake runs use, changeable between reads.
private final class ModeBox: Sendable {
    private let value: Mutex<String>

    init(_ mode: String) { value = Mutex(mode) }

    var mode: String {
        get { value.withLock { $0 } }
        set { value.withLock { $0 = newValue } }
    }
}

/// An `AntigravityQuotaService` over `fake-agy.sh`, run through `/usr/bin/env` so each test sets its own
/// `FAKE_AGY_MODE` and `FAKE_AGY_LOG`. The binary lookup is injected: no real `agy` is ever found or launched.
private final class ServiceHarness: Sendable {
    static let now = Date(timeIntervalSince1970: 1_796_780_000)

    let script: URL
    let log: URL
    /// Written by `hang`: the pid of the fake.
    let pidFile: URL
    let service: AntigravityQuotaService
    private let outcomes = Recorder<AntigravityQuotaOutcome>()
    private let currentMode: ModeBox

    init(_ mode: String, binary: URL?? = nil, timeout: TimeInterval = 5) throws {
        let script = try #require(
            Bundle.module.url(forResource: "fake-agy", withExtension: "sh", subdirectory: "Fixtures/antigravity")
        )
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("fake-agy-\(UUID().uuidString).log")
        let pidFile = FileManager.default.temporaryDirectory.appendingPathComponent("fake-agy-\(UUID().uuidString).pid")
        self.script = script
        self.log = log
        self.pidFile = pidFile
        let currentMode = ModeBox(mode)
        self.currentMode = currentMode
        let located = binary ?? script
        let outcomes = outcomes
        service = AntigravityQuotaService(
            locate: { located },
            run: { executable, arguments in
                await ProcessRunner.run(
                    executable: URL(fileURLWithPath: "/usr/bin/env"),
                    arguments: [
                        "FAKE_AGY_MODE=\(currentMode.mode)", "FAKE_AGY_LOG=\(log.path)",
                        "FAKE_AGY_PIDFILE=\(pidFile.path)", executable.path,
                    ] + arguments,
                    timeout: timeout, outputLimit: AppConstants.antigravityOutputLimit
                )
            },
            now: { Self.now },
            apply: { outcomes.append($0) }
        )
    }

    /// The mode of the next runs.
    func setMode(_ mode: String) { currentMode.mode = mode }

    /// The pid `hang` wrote, once it did. Generous: on a loaded CI runner the two spawns before it (`--version`, then
    /// the read) took over 5 s; the wait only costs time when the test fails.
    func fakePid(within seconds: TimeInterval = 20) async -> pid_t? {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if let text = try? String(contentsOf: pidFile, encoding: .utf8),
               let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)) { return pid }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return nil
    }

    var applied: [AntigravityQuotaOutcome] { outcomes.all }

    /// The arguments of every `agy` invocation, in order.
    var invocations: [String] {
        let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").map(String.init)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: log)
        try? FileManager.default.removeItem(at: pidFile)
    }
}

struct AntigravityQuotaServiceTests {
    @Test func okReadAppliesAntigravityLimits() async throws {
        let harness = try ServiceHarness("ok")
        defer { harness.cleanUp() }

        await harness.service.readNow()

        guard case .limits(let limits) = try #require(harness.applied.first) else {
            Issue.record("expected limits, got \(harness.applied)")
            return
        }
        #expect(limits.provider == .antigravity)
        #expect(limits.source == .antigravityCLI)
        #expect(limits.weekly?.usedPercent == 100)
        #expect(limits.groups?.map(\.name) == ["Gemini Models"])
        #expect(limits.observedAt == ServiceHarness.now)
        #expect(harness.applied.first?.integrationStatus == .ready)
        #expect(await harness.service.failures == 0)
    }

    @Test func twoGroupsApplied() async throws {
        let harness = try ServiceHarness("twoGroups")
        defer { harness.cleanUp() }

        await harness.service.readNow()

        guard case .limits(let limits) = try #require(harness.applied.first) else {
            Issue.record("expected limits, got \(harness.applied)")
            return
        }
        #expect(limits.groups?.map(\.name) == ["Gemini Models", "Claude and GPT Models"])
        #expect(limits.fiveHour != nil && limits.weekly != nil)
    }

    @Test func missingBinaryReportsNotInstalled() async throws {
        let harness = try ServiceHarness("ok", binary: .some(nil))
        defer { harness.cleanUp() }

        await harness.service.readNow()

        #expect(harness.applied == [.binaryMissing])
        #expect(harness.applied.first?.integrationStatus == .notInstalled)
        #expect(harness.invocations.isEmpty)
        #expect(await harness.service.failures == 0)
    }

    @Test func oldVersionReportsUnsupportedVersionWithoutRunningUsage() async throws {
        let harness = try ServiceHarness("old")
        defer { harness.cleanUp() }

        await harness.service.readNow()

        #expect(harness.applied == [.outdated("agy 1.5.21")])
        #expect(harness.applied.first?.integrationStatus == .unsupportedVersion)
        #expect(harness.invocations == ["--version"])
        #expect(await harness.service.failures == 0)
    }

    @Test func versionIsCheckedOncePerBinary() async throws {
        let harness = try ServiceHarness("ok")
        defer { harness.cleanUp() }

        await harness.service.readNow()
        await harness.service.readNow()

        #expect(harness.invocations == ["--version", "usage --json", "usage --json"])
    }

    @Test func errorStatusAndGarbageAreUnsupportedVersion() async throws {
        for mode in ["errorStatus", "garbage"] {
            let harness = try ServiceHarness(mode)
            defer { harness.cleanUp() }

            await harness.service.readNow()

            guard case .failure(.unsupportedFormat) = try #require(harness.applied.first) else {
                Issue.record("\(mode): expected unsupportedFormat, got \(harness.applied)")
                continue
            }
            #expect(harness.applied.first?.integrationStatus == .unsupportedVersion)
        }
    }

    @Test func nonZeroExitIsTransient() async throws {
        let harness = try ServiceHarness("exit2")
        defer { harness.cleanUp() }

        await harness.service.readNow()

        #expect(harness.applied == [.failure(.exited(2))])
        #expect(await harness.service.failures == 1)
    }

    @Test func hungOrFloodingAgyIsTransientAndKeepsReading() async throws {
        let box = try EngineSandbox()
        defer { box.cleanUp() }
        let engine = try box.makeEngine()
        let harness = try ServiceHarness("ok", timeout: 1)
        defer { harness.cleanUp() }
        let now = ServiceHarness.now

        await harness.service.readNow()
        guard case .limits(let reading) = try #require(harness.applied.first) else {
            Issue.record("expected limits, got \(harness.applied)")
            return
        }
        _ = try await engine.applyAntigravityQuota(.limits(reading), now: now)
        harness.setMode("hang")
        await harness.service.readNow()
        harness.setMode("flood")
        await harness.service.readNow()

        #expect(Array(harness.applied.dropFirst()) == [.failure(.timedOut), .failure(.outputTooLarge)])
        #expect(await harness.service.failures == 2)
        var state = try await engine.rebuild(now: now)
        for (index, outcome) in harness.applied.dropFirst().enumerated() {
            state = try await engine.applyAntigravityQuota(outcome, now: now.addingTimeInterval(Double(index + 1) * 60))
        }
        #expect(state.limits[.antigravity]?.source == .antigravityCLI)
        #expect(state.limits[.antigravity]?.weekly != nil)
        guard case .transientError = try #require(state.integrations[.antigravity]) else {
            Issue.record("expected a transient status, got \(String(describing: state.integrations[.antigravity]))")
            return
        }
    }

    @Test func failuresAccumulateAndAGoodReadResetsThem() async throws {
        let harness = try ServiceHarness("hang", timeout: 1)
        defer { harness.cleanUp() }

        await harness.service.readNow()
        await harness.service.readNow()
        #expect(await harness.service.failures == 2)

        harness.setMode("ok")
        await harness.service.readNow()
        #expect(await harness.service.failures == 0)
    }

    @Test func shutDownKillsTheReadInFlight() async throws {
        let harness = try ServiceHarness("hang", timeout: 30)
        defer { harness.cleanUp() }

        let read = Task { await harness.service.readNow() }
        let pid = try #require(await harness.fakePid())
        #expect(kill(pid, 0) == 0)

        let started = Date()
        await harness.service.shutDown()

        #expect(Date().timeIntervalSince(started) < 5)
        // Gone when shutDown returns (a dead child is reaped by `ProcessRunner`'s own wait; allow no grace here).
        #expect(kill(pid, 0) != 0 && errno == ESRCH)
        await read.value
        #expect(harness.applied.isEmpty)
        let invocations = harness.invocations
        await harness.service.readNow()
        #expect(harness.invocations == invocations)
    }

    @Test func concurrentReadsRunUsageOnce() async throws {
        let harness = try ServiceHarness("ok")
        defer { harness.cleanUp() }

        async let first: Void = harness.service.readNow()
        async let second: Void = harness.service.readNow()
        async let third: Void = harness.service.readNow()
        _ = await (first, second, third)

        #expect(harness.invocations.filter { $0 == "usage --json" }.count == 1)
        #expect(harness.applied.count == 1)
    }

    @Test func neverRunsAnythingButVersionAndUsage() async throws {
        for mode in ["ok", "twoGroups", "errorStatus", "garbage", "exit2", "old"] {
            let harness = try ServiceHarness(mode)
            defer { harness.cleanUp() }
            await harness.service.readNow()
            #expect(Set(harness.invocations).isSubset(of: ["--version", "usage --json"]), "\(mode): \(harness.invocations)")
        }
    }

    @Test func shutDownStopsLaterReads() async throws {
        let harness = try ServiceHarness("ok")
        defer { harness.cleanUp() }

        await harness.service.readNow()
        await harness.service.suspend()
        await harness.service.shutDown()
        await harness.service.readNow()

        #expect(harness.applied.count == 1)
        #expect(harness.invocations == ["--version", "usage --json"])
    }

    @Test func versionThatDoesNotParseIsOutdatedAndAskedAgain() async throws {
        let counter = Recorder<String>()
        let service = AntigravityQuotaService(
            locate: { URL(fileURLWithPath: "/fake/agy") },
            run: { _, arguments in
                counter.append(arguments.joined(separator: " "))
                return ProcessResult(status: 0, stdout: Data("nightly\n".utf8), stderr: Data(), timedOut: false, truncated: false)
            },
            apply: { _ in }
        )
        await service.readNow()
        await service.readNow()
        #expect(counter.all == ["--version", "--version"])
        #expect(await service.failures == 0)
    }

    @Test func versionThatFailsIsTransientAndNotCached() async throws {
        let counter = Recorder<String>()
        let outcomes = Recorder<AntigravityQuotaOutcome>()
        let service = AntigravityQuotaService(
            locate: { URL(fileURLWithPath: "/fake/agy") },
            run: { _, arguments in
                counter.append(arguments.joined(separator: " "))
                return ProcessResult(status: 3, stdout: Data(), stderr: Data(), timedOut: false, truncated: false)
            },
            apply: { outcomes.append($0) }
        )
        await service.readNow()
        await service.readNow()
        #expect(outcomes.all == [.failure(.exited(3)), .failure(.exited(3))])
        #expect(counter.all == ["--version", "--version"])
        #expect(await service.failures == 2)
    }

    @Test func launchFailureIsTransient() async throws {
        let outcomes = Recorder<AntigravityQuotaOutcome>()
        let service = AntigravityQuotaService(
            locate: { URL(fileURLWithPath: "/fake/agy") },
            run: { _, _ in
                ProcessResult(
                    status: ProcessRunner.launchFailureStatus, stdout: Data(), stderr: Data("nope".utf8),
                    timedOut: false, truncated: false
                )
            },
            apply: { outcomes.append($0) }
        )
        await service.readNow()
        #expect(outcomes.all == [.failure(.launchFailed("nope"))])
    }
}

struct AntigravityBinaryLocatorTests {
    @Test func environmentOverrideWinsAndOnlyExecutablesCount() throws {
        let home = URL(fileURLWithPath: "/home/test")
        let candidates = ["/opt/homebrew/bin/agy", "/home/test/.local/bin/agy", "/custom/agy"]

        #expect(
            AntigravityBinaryLocator.locate(
                environment: ["AGY_BINARY": "/custom/agy"], home: home, isExecutable: candidates.contains
            )?.path == "/custom/agy"
        )
        #expect(
            AntigravityBinaryLocator.locate(environment: [:], home: home, isExecutable: candidates.contains)?.path
                == "/opt/homebrew/bin/agy"
        )
        #expect(
            AntigravityBinaryLocator.locate(
                environment: ["AGY_BINARY": ""], home: home, isExecutable: { $0 == "/home/test/.local/bin/agy" }
            )?.path == "/home/test/.local/bin/agy"
        )
        #expect(AntigravityBinaryLocator.locate(environment: [:], home: home, isExecutable: { _ in false }) == nil)
    }
}
