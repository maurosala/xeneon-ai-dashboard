import Foundation
import Testing
@testable import DashboardCore

/// The Mac's CPU and memory in the top bar (spec: spacing-and-system-load): CPU from two tick samples, memory from the
/// kernel's free level and pressure level, each with its level (normal, amber, red).
struct SystemLoadTests {
    @Test func cpuIsTheBusyShareOfTheTicksBetweenTwoSamples() {
        let earlier = CPUTicks(user: 100, system: 50, idle: 800, nice: 50)
        let later = CPUTicks(user: 160, system: 70, idle: 900, nice: 70)
        // Busy 60 + 20 + 20 = 100 of 200 ticks.
        #expect(later.busyPercent(since: earlier) == 50)
    }

    @Test func cpuHasNoValueWithoutTicksBetweenTheSamples() {
        let sample = CPUTicks(user: 1, system: 1, idle: 1, nice: 1)
        #expect(sample.busyPercent(since: sample) == nil)
        // Counters that went back (a wrap or a reset) give no value rather than a wrong one.
        #expect(sample.busyPercent(since: CPUTicks(user: 5, system: 5, idle: 5, nice: 5)) == nil)
    }

    @Test func cpuRoundsToTheNearestPercent() {
        let earlier = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
        #expect(CPUTicks(user: 2, system: 0, idle: 1, nice: 0).busyPercent(since: earlier) == 67)
    }

    @Test func cpuTurnsAmberAt80AndRedAt95() {
        #expect(LoadLevel(cpuPercent: 79) == .normal)
        #expect(LoadLevel(cpuPercent: 80) == .warning)
        #expect(LoadLevel(cpuPercent: 94) == .warning)
        #expect(LoadLevel(cpuPercent: 95) == .critical)
    }

    @Test func memoryPressureIsTheShareNotFree() {
        #expect(SystemLoad.memoryPercent(freeLevel: 59) == 41)
        #expect(SystemLoad.memoryPercent(freeLevel: 0) == 100)
        #expect(SystemLoad.memoryPercent(freeLevel: 140) == 0)
        #expect(SystemLoad.memoryPercent(freeLevel: -3) == 100)
    }

    @Test func memoryLevelFollowsTheKernelPressureLevel() {
        #expect(LoadLevel(kernelPressureLevel: 1) == .normal)
        #expect(LoadLevel(kernelPressureLevel: 2) == .warning)
        #expect(LoadLevel(kernelPressureLevel: 4) == .critical)
        #expect(LoadLevel(kernelPressureLevel: 0) == .normal)
    }

    @Test func theProbeReadsThisMac() {
        let first = SystemLoadProbe.cpuTicks()
        let memory = SystemLoadProbe.memory()
        #expect(first != nil)
        #expect(memory.map { (0...100).contains($0.percent) } == true)
    }

    @Test func aSamplerNeedsTwoReadsForTheCPU() {
        var ticks = [CPUTicks(user: 0, system: 0, idle: 0, nice: 0), CPUTicks(user: 30, system: 0, idle: 70, nice: 0)]
        var sampler = SystemLoadSampler(
            cpuTicks: { ticks.isEmpty ? nil : ticks.removeFirst() },
            memory: { SystemLoad.Memory(percent: 41, level: .warning) }
        )
        #expect(sampler.sample() == nil)
        #expect(sampler.sample() == SystemLoad(
            cpuPercent: 30, cpuLevel: .normal, memory: SystemLoad.Memory(percent: 41, level: .warning)
        ))
        // Ticks unreadable: no load rather than a stale one.
        #expect(sampler.sample() == nil)
    }
}
