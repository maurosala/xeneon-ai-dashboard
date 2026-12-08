import AppKit
import Darwin
import DashboardCore

/// "Apri nell'app": the app a session's process runs under, found by walking its parents (`ProcessAncestry`). Parents
/// come from `sysctl(KERN_PROC_PID)`, no shell; an app is a running application with a bundle id and a regular
/// activation policy (helpers and agents have bundle ids too, but cannot be brought to the front).
@MainActor
enum HostApplicationLocator {
    static func hostApplication(for pid: Int32) -> HostApplication? {
        guard let host = ProcessAncestry.hostApplication(for: pid, parent: parentPID, isApp: isApp),
              let app = NSRunningApplication(processIdentifier: host) else { return nil }
        return HostApplication(name: app.localizedName ?? app.bundleIdentifier ?? "") { app.activate() }
    }

    private static func isApp(_ pid: Int32) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return false }
        return app.bundleIdentifier != nil && app.activationPolicy == .regular
    }

    /// The parent pid, or `nil` when the process is gone or cannot be read.
    nonisolated static func parentPID(_ pid: Int32) -> Int32? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info.kp_eproc.e_ppid
    }
}
