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
