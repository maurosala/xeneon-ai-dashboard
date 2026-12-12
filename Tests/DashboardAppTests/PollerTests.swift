import Foundation
import Testing
import DashboardCore
@testable import XeneonAIDashboard

@MainActor
struct PollerTests {
    private let hidden = DisplayPresence(isWindowVisible: false, areDisplaysAwake: true)
    private let visible = DisplayPresence(isWindowVisible: true, areDisplaysAwake: true)
    private let asleep = DisplayPresence(isWindowVisible: false, areDisplaysAwake: false)

    @Test func manualReadAndWakeRespectProviderBackoffAndShutdown() async throws {
        let service = TestQuotaService()
        let poller = ProviderQuotaPoller(service: service)
        poller.start(presence: visible)
        try await waitFor { await service.calls == [.read] }
        try await waitFor { await service.backoffWasRead }

        poller.update(hidden)
        poller.requestRefresh()
        poller.update(asleep)
        poller.requestRefresh()
        try await waitFor { await service.calls == [.read, .suspend] }

        poller.update(hidden)
        try await waitFor { await service.calls == [.read, .suspend, .read] }
        await poller.shutDown()
        poller.requestRefresh()
        poller.update(visible)
        #expect(await service.calls == [.read, .suspend, .read, .shutdown])
    }

    @Test func quickWakeWaitsForSuspensionAndManualReadStillWorks() async throws {
        let service = TestQuotaService(failureCount: 0, holdsSuspension: true)
        let poller = ProviderQuotaPoller(service: service)
        poller.start(presence: visible)
        defer { Task { await service.finishSuspending(); await poller.shutDown() } }
        try await waitFor { await service.calls == [.read] }
        try await waitFor { await service.backoffWasRead }

        poller.update(asleep)
        poller.update(visible)
        try await waitFor { await service.calls == [.read, .suspend] }
        await service.finishSuspending()
        try await waitFor { await service.calls == [.read, .suspend, .read] }

        try await waitFor { await service.completedChecks == 2 }
        poller.requestRefresh()
        try await waitFor { await service.calls == [.read, .suspend, .read, .read] }
    }

    @Test func claudeAgentsPollsWhenAwakeAndUsesTheCLIReader() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let binary = folder.appendingPathComponent("claude")
        let script = """
        #!/bin/sh
        [ "$#" -eq 3 ] && [ "$1" = agents ] && [ "$2" = --json ] && [ "$3" = --all ] || exit 44
        printf '[]'
        """
        try script.write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)

        var outcomes: [IntegrationStatus] = []
        let poller = ClaudeAgentsPoller(readOutcome: { .read(await ClaudeAgentsReader.read(executable: binary)) }) {
            outcomes.append($0.integrationStatus)
        }
        poller.start(presence: asleep)
        defer { poller.stop() }
        poller.requestRefresh()
        #expect(outcomes.isEmpty)

        poller.update(hidden)
        try await waitFor { outcomes == [.ready] }
        poller.update(visible)
        poller.requestRefresh()
        try await waitFor { outcomes == [.ready, .ready] }
    }
}

private actor TestQuotaService: ProviderQuotaService {
    enum Call: Equatable { case read, suspend, shutdown }
    private(set) var calls: [Call] = []
    private(set) var completedChecks = 0
    private let failureCount: Int
    private let holdsSuspension: Bool
    private var resumeSuspension: CheckedContinuation<Void, Never>?

    init(failureCount: Int = 2, holdsSuspension: Bool = false) {
        self.failureCount = failureCount
        self.holdsSuspension = holdsSuspension
    }

    var backoffWasRead: Bool { completedChecks > 0 }

    var failures: Int {
        completedChecks += 1
        return failureCount
    }

    func readNow() { calls.append(.read) }
    func shutDown() { calls.append(.shutdown) }

    func suspend() async {
        calls.append(.suspend)
        if holdsSuspension {
            await withCheckedContinuation { resumeSuspension = $0 }
        }
    }

    func finishSuspending() {
        resumeSuspension?.resume()
        resumeSuspension = nil
    }
}
