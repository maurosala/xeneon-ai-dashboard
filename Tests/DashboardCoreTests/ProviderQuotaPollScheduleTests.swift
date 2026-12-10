import Foundation
import Testing
@testable import DashboardCore

struct ProviderQuotaPollScheduleTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func delay(lastReadAt: Date?, visible: Bool = true, asleep: Bool = false, failures: Int = 0) -> TimeInterval? {
        ProviderQuotaPollSchedule.delay(
            lastReadAt: lastReadAt, now: now, visible: visible, displaysAsleep: asleep, failures: failures
        )
    }

    @Test func visibleHiddenAsleepIntervals() {
        #expect(delay(lastReadAt: now, visible: true) == 60)
        #expect(delay(lastReadAt: now, visible: false) == 300)
        #expect(delay(lastReadAt: now, visible: true, asleep: true) == nil)
        #expect(delay(lastReadAt: nil, visible: false, asleep: true) == nil)
    }

    @Test func neverReadReadsAtOnce() {
        #expect(delay(lastReadAt: nil, visible: true) == 0)
        #expect(delay(lastReadAt: nil, visible: false, failures: 3) == 0)
    }

    @Test func waitsWhatIsLeftOfTheInterval() {
        #expect(delay(lastReadAt: now.addingTimeInterval(-20), visible: true) == 40)
        #expect(delay(lastReadAt: now.addingTimeInterval(-400), visible: false) == 0)
    }

    @Test func failuresBackOffUpToMax() {
        #expect(delay(lastReadAt: now, visible: true, failures: 2) == 240)
        #expect(delay(lastReadAt: now, visible: true, failures: 10) == 1800)
        #expect(delay(lastReadAt: now, visible: false, failures: 3) == 1800)
        #expect(delay(lastReadAt: now, visible: true, failures: Int.max) == 1800)
    }

    @Test func clockSetBackNeverWaitsMoreThanOneInterval() {
        let future = now.addingTimeInterval(7200)
        #expect(delay(lastReadAt: future, visible: true) == 60)
        #expect(delay(lastReadAt: future, visible: false) == 300)
        #expect(delay(lastReadAt: future, visible: true, failures: 1) == 120)
    }
}

struct CodexQuotaOutcomeTests {
    private let limits = ProviderLimits(provider: .codex, fiveHour: nil, weekly: nil, observedAt: Date(), source: .codexAppServer)

    @Test func statusForEachOutcome() {
        #expect(CodexQuotaOutcome.binaryMissing.integrationStatus == .notInstalled)
        #expect(CodexQuotaOutcome.limits(limits).integrationStatus == .ready)
        #expect(CodexQuotaOutcome.account(.signedOut).integrationStatus == .loginRequired)
        #expect(CodexQuotaOutcome.account(.apiKey).integrationStatus == .quotaNotApplicable)
        #expect(CodexQuotaOutcome.account(.otherProvider("amazonBedrock")).integrationStatus == .quotaNotApplicable)
        #expect(CodexQuotaOutcome.account(.chatgpt(plan: "plus")).integrationStatus == .ready)
        #expect(CodexQuotaOutcome.failure(.unsupportedFormat("x")).integrationStatus == .unsupportedVersion)
        #expect(
            CodexQuotaOutcome.failure(.timedOut).integrationStatus
                == .transientError(CodexAppServerError.timedOut.description)
        )
        #expect(
            CodexQuotaOutcome.failure(.processExited(3)).integrationStatus
                == .transientError(CodexAppServerError.processExited(3).description)
        )
        #expect(
            CodexQuotaOutcome.failure(.unreadableStream("x")).integrationStatus
                == .transientError(CodexAppServerError.unreadableStream("x").description)
        )
    }
}
