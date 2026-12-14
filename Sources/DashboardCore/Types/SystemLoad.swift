/// The Mac's CPU and memory, as the top bar shows them (spec: spacing-and-system-load).
public struct SystemLoad: Equatable, Sendable {
    /// Memory pressure: the share not free (`kern.memorystatus_level`), with the kernel's pressure level.
    public struct Memory: Equatable, Sendable {
        public let percent: Int
        public let level: LoadLevel

        public init(percent: Int, level: LoadLevel) {
            self.percent = percent
            self.level = level
        }
    }

    public let cpuPercent: Int
    public let cpuLevel: LoadLevel
    public let memory: Memory

    public init(cpuPercent: Int, cpuLevel: LoadLevel, memory: Memory) {
        self.cpuPercent = cpuPercent
        self.cpuLevel = cpuLevel
        self.memory = memory
    }

    /// `100 − freeLevel`, kept within 0…100.
    public static func memoryPercent(freeLevel: Int) -> Int {
        100 - min(max(freeLevel, 0), 100)
    }
}

/// How loaded a reading is: the readout's colour.
public enum LoadLevel: Equatable, Sendable {
    case normal
    case warning
    case critical

    public init(cpuPercent: Int) {
        self = cpuPercent >= AppConstants.cpuCriticalPercent ? .critical
            : cpuPercent >= AppConstants.cpuWarningPercent ? .warning : .normal
    }

    /// From `kern.memorystatus_vm_pressure_level`; an unknown value is normal.
    public init(kernelPressureLevel: Int32) {
        self = switch kernelPressureLevel {
        case AppConstants.kernelPressureCritical: .critical
        case AppConstants.kernelPressureWarning: .warning
        default: .normal
        }
    }
}

/// The processor ticks of all cores since boot (`host_cpu_load_info`).
public struct CPUTicks: Equatable, Sendable {
    public let user: UInt64
    public let system: UInt64
    public let idle: UInt64
    public let nice: UInt64

    public init(user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }

    /// The busy share (user + system + nice) of the ticks since `earlier`, rounded; `nil` without ticks between them or
    /// when a counter went back.
    public func busyPercent(since earlier: CPUTicks) -> Int? {
        guard user >= earlier.user, system >= earlier.system, idle >= earlier.idle, nice >= earlier.nice else {
            return nil
        }
        let busy = (user - earlier.user) + (system - earlier.system) + (nice - earlier.nice)
        let total = busy + (idle - earlier.idle)
        guard total > 0 else { return nil }
        return Int((Double(busy) * 100 / Double(total)).rounded())
    }
}
