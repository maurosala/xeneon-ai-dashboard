import Foundation
import Testing
@testable import DashboardCore

struct AgentsPollScheduleTests {
    @Test func intervalsVisibleHiddenAsleep() {
        #expect(AgentsPollSchedule.interval(visible: true, displaysAsleep: false) == 2)
        #expect(AgentsPollSchedule.interval(visible: false, displaysAsleep: false) == 15)
        #expect(AgentsPollSchedule.interval(visible: true, displaysAsleep: true) == nil)
        #expect(AgentsPollSchedule.interval(visible: false, displaysAsleep: true) == nil)
    }
}

struct AgentsPollDelayTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func neverReadReadsAtOnce() {
        #expect(AgentsPollSchedule.delay(lastReadAt: nil, now: now, visible: true, displaysAsleep: false) == 0)
        #expect(AgentsPollSchedule.delay(lastReadAt: nil, now: now, visible: false, displaysAsleep: false) == 0)
    }

    @Test func waitsWhatIsLeftOfTheInterval() {
        let last = now.addingTimeInterval(-0.5)
        #expect(AgentsPollSchedule.delay(lastReadAt: last, now: now, visible: true, displaysAsleep: false) == 1.5)
        #expect(AgentsPollSchedule.delay(lastReadAt: last, now: now, visible: false, displaysAsleep: false) == 14.5)
    }

    @Test func becomingVisibleAfterALongHiddenWaitReadsAtOnce() {
        let last = now.addingTimeInterval(-10)
        #expect(AgentsPollSchedule.delay(lastReadAt: last, now: now, visible: true, displaysAsleep: false) == 0)
    }

    @Test func clockSetBackNeverWaitsMoreThanOneInterval() {
        let last = now.addingTimeInterval(3600)
        #expect(AgentsPollSchedule.delay(lastReadAt: last, now: now, visible: true, displaysAsleep: false) == 2)
        #expect(AgentsPollSchedule.delay(lastReadAt: last, now: now, visible: false, displaysAsleep: false) == 15)
    }

    @Test func asleepNeverSchedules() {
        #expect(AgentsPollSchedule.delay(lastReadAt: nil, now: now, visible: true, displaysAsleep: true) == nil)
        #expect(AgentsPollSchedule.delay(lastReadAt: now, now: now, visible: false, displaysAsleep: true) == nil)
    }
}

struct ClaudeAgentsPollOutcomeTests {
    private struct Failure: Error, CustomStringConvertible {
        var description: String { "boom" }
    }

    @Test func statusForEachOutcome() {
        #expect(ClaudeAgentsPollOutcome.binaryMissing.integrationStatus == .notInstalled)
        #expect(ClaudeAgentsPollOutcome.read(.success([])).integrationStatus == .ready)
        #expect(ClaudeAgentsPollOutcome.read(.failure(Failure())).integrationStatus == .transientError("boom"))
        #expect(
            ClaudeAgentsPollOutcome.read(.failure(ClaudeAgentsError.timedOut)).integrationStatus
                == .transientError(ClaudeAgentsError.timedOut.description)
        )
    }
}
