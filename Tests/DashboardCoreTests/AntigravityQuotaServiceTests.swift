import Foundation
import Synchronization
import Testing
@testable import DashboardCore

private final class Recorder<Element: Sendable>: Sendable {
    private let items = Mutex<[Element]>([])

    func append(_ item: Element) { items.withLock { $0.append(item) } }
    var all: [Element] { items.withLock { $0 } }
}

/// An `AntigravityQuotaService` over `fake-agy.sh`, run through `/usr/bin/env` so each test sets its own
/// `FAKE_AGY_MODE` and `FAKE_AGY_LOG`. The binary lookup is injected: no real `agy` is ever found or launched.
private final class ServiceHarness: Sendable {
    static let now = Date(timeIntervalSince1970: 1_796_780_000)

    let script: URL
    let log: URL
    let service: AntigravityQuotaService
    private let outcomes = Recorder<AntigravityQuotaOutcome>()

    init(_ mode: String, binary: URL?? = nil, timeout: TimeInterval = 5) throws {
        let script = try #require(
            Bundle.module.url(forResource: "fake-agy", withExtension: "sh", subdirectory: "Fixtures/antigravity")
        )
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("fake-agy-\(UUID().uuidString).log")
        self.script = script
        self.log = log
        let located = binary ?? script
        let outcomes = outcomes
        service = AntigravityQuotaService(
            locate: { located },
            run: { executable, arguments in
                await ProcessRunner.run(
                    executable: URL(fileURLWithPath: "/usr/bin/env"),
                    arguments: ["FAKE_AGY_MODE=\(mode)", "FAKE_AGY_LOG=\(log.path)", executable.path] + arguments,
                    timeout: timeout, outputLimit: AppConstants.antigravityOutputLimit
                )
            },
            now: { Self.now },
            apply: { outcomes.append($0) }
        )
    }

    var applied: [AntigravityQuotaOutcome] { outcomes.all }

    /// The arguments of every `agy` invocation, in order.
    var invocations: [String] {
        let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").map(String.init)
    }

    func cleanUp() { try? FileManager.default.removeItem(at: log) }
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

    /// The engine keeping the first reading across these failures is `applyAntigravityQuotaStoresReadingAndStatus`.
    @Test func hungOrFloodingAgyIsTransientAndKeepsReading() async throws {
        let ok = try ServiceHarness("ok")
        defer { ok.cleanUp() }
        let hung = try ServiceHarness("hang", timeout: 1)
        defer { hung.cleanUp() }
        let flooding = try ServiceHarness("flood")
        defer { flooding.cleanUp() }

        await ok.service.readNow()
        await hung.service.readNow()
        await flooding.service.readNow()

        #expect(hung.applied == [.failure(.timedOut)])
        #expect(flooding.applied == [.failure(.outputTooLarge)])
        for failed in [hung, flooding] {
            #expect(await failed.service.failures == 1)
            guard case .transientError = try #require(failed.applied.first).integrationStatus else {
                Issue.record("expected a transient status, got \(failed.applied)")
                continue
            }
        }
    }

    @Test func failuresAccumulateAndAGoodReadResetsThem() async throws {
        let hung = try ServiceHarness("hang", timeout: 1)
        defer { hung.cleanUp() }

        await hung.service.readNow()
        await hung.service.readNow()
        #expect(await hung.service.failures == 2)

        let ok = try ServiceHarness("ok")
        defer { ok.cleanUp() }
        await ok.service.readNow()
        #expect(await ok.service.failures == 0)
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
