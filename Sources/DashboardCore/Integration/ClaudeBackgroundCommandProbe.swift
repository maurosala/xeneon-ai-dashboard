import Darwin

/// Whether a Claude session still runs a Bash tool command in the background: a direct child of its `claude` process
/// whose arguments carry `ClaudeAgentsKeys.shellSnapshotMarker` (spec: background-command-tag). Only the marker is
/// looked for: the rest of the command line is never kept, logged or shown. Claude Code's own git watcher and other
/// children do not count.
public enum ClaudeBackgroundCommandProbe {
    private typealias Keys = ClaudeAgentsKeys

    /// The entries with `hasBackgroundCommand` filled for those with a pid.
    public static func annotate(
        _ entries: [ClaudeAgentEntry], hasBackgroundCommand: (Int32) -> Bool = { hasBackgroundCommand(pid: $0) }
    ) -> [ClaudeAgentEntry] {
        entries.map { entry in
            var annotated = entry
            annotated.hasBackgroundCommand = entry.pid.map(hasBackgroundCommand) ?? false
            return annotated
        }
    }

    public static func hasBackgroundCommand(pid: Int32) -> Bool {
        hasBackgroundCommand(pid: pid, children: childPIDs(of:), arguments: arguments(of:))
    }

    static func hasBackgroundCommand(
        pid: Int32, children: (Int32) -> [Int32], arguments: (Int32) -> [String]?
    ) -> Bool {
        children(pid).contains { child in arguments(child).map(isBashToolCommand) ?? false }
    }

    static func isBashToolCommand(_ arguments: [String]) -> Bool {
        arguments.contains { $0.contains(Keys.shellSnapshotMarker) }
    }

    /// The direct children of `pid`; empty when they cannot be listed.
    static func childPIDs(of pid: Int32) -> [Int32] {
        let estimate = proc_listchildpids(pid, nil, 0)
        guard estimate >= 0 else { return [] }
        let capacity = Int(estimate) + Keys.childPIDsHeadroom
        var pids = [Int32](repeating: 0, count: capacity)
        let count = pids.withUnsafeMutableBytes { buffer in
            proc_listchildpids(pid, buffer.baseAddress, Int32(buffer.count))
        }
        guard count > 0 else { return [] }
        return Array(pids.prefix(min(Int(count), capacity))).filter { $0 > 0 }
    }

    /// The arguments of `pid` (`KERN_PROCARGS2`: argc, the executable path, padding, then argc strings); nil when they
    /// cannot be read (process gone, another user's).
    static func arguments(of pid: Int32) -> [String]? {
        guard pid > 0 else { return nil }
        var mib = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, u_int(mib.count), nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, u_int(mib.count), &buffer, &size, nil, 0) == 0 else { return nil }
        return parseProcArgs(Array(buffer.prefix(size)))
    }

    /// The argv of a `KERN_PROCARGS2` buffer.
    static func parseProcArgs(_ buffer: [UInt8]) -> [String]? {
        let countSize = MemoryLayout<Int32>.size
        guard buffer.count > countSize else { return nil }
        let argc = buffer.prefix(countSize).withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        guard argc >= 0 else { return nil }
        var index = countSize
        while index < buffer.count, buffer[index] != 0 { index += 1 }   // executable path
        while index < buffer.count, buffer[index] == 0 { index += 1 }   // padding
        var arguments: [String] = []
        while arguments.count < argc, index < buffer.count {
            let start = index
            while index < buffer.count, buffer[index] != 0 { index += 1 }
            arguments.append(String(decoding: buffer[start..<index], as: UTF8.self))
            index += 1
        }
        return arguments
    }
}
