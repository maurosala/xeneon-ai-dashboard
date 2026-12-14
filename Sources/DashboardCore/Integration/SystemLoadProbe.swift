import Darwin

/// Reads the Mac's processor ticks and memory pressure from the kernel. Local only: nothing is kept, logged or sent.
public enum SystemLoadProbe {
    private static let freeLevelName = "kern.memorystatus_level"
    private static let pressureLevelName = "kern.memorystatus_vm_pressure_level"

    /// `host_statistics(HOST_CPU_LOAD_INFO)`; `nil` when the call fails.
    public static func cpuTicks() -> CPUTicks? {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let ticks = info.cpu_ticks
        return CPUTicks(
            user: UInt64(ticks.0), system: UInt64(ticks.1), idle: UInt64(ticks.2), nice: UInt64(ticks.3)
        )
    }

    /// The memory pressure; `nil` when the free level cannot be read (a missing pressure level reads as normal).
    public static func memory() -> SystemLoad.Memory? {
        guard let free = int32(named: freeLevelName) else { return nil }
        let level = int32(named: pressureLevelName).map(LoadLevel.init(kernelPressureLevel:)) ?? .normal
        return SystemLoad.Memory(percent: SystemLoad.memoryPercent(freeLevel: Int(free)), level: level)
    }

    private static func int32(named name: String) -> Int32? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : nil
    }
}

/// Turns successive reads into a `SystemLoad`: the CPU needs the previous ticks, so the first read gives none.
public struct SystemLoadSampler {
    private let cpuTicks: () -> CPUTicks?
    private let memory: () -> SystemLoad.Memory?
    private var previous: CPUTicks?

    public init(
        cpuTicks: @escaping () -> CPUTicks? = SystemLoadProbe.cpuTicks,
        memory: @escaping () -> SystemLoad.Memory? = SystemLoadProbe.memory
    ) {
        self.cpuTicks = cpuTicks
        self.memory = memory
    }

    /// Forgets the previous ticks, so a read after a pause does not average over it.
    public mutating func reset() {
        previous = nil
    }

    public mutating func sample() -> SystemLoad? {
        let current = cpuTicks()
        defer { previous = current }
        guard let current, let previous, let percent = current.busyPercent(since: previous), let memory = memory() else {
            return nil
        }
        return SystemLoad(cpuPercent: percent, cpuLevel: LoadLevel(cpuPercent: percent), memory: memory)
    }
}
