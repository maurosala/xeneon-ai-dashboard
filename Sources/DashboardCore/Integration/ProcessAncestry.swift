/// Which app a process runs under, for "Apri nell'app" (pure: the process table comes in as functions, so the walk is
/// tested with a fake one; the app reads the real parents with `sysctl`).
public enum ProcessAncestry {
    /// The process itself or its nearest ancestor that `isApp`. The walk ends without a host at the kernel (0) or
    /// launchd (1), which are never returned, at an unknown parent, at a pid already visited (a cycle in a corrupt or
    /// racing table) and after `AppConstants.processAncestryMaxDepth` processes.
    public static func hostApplication(for pid: Int32, parent: (Int32) -> Int32?, isApp: (Int32) -> Bool) -> Int32? {
        var current = pid
        var visited: Set<Int32> = []
        for _ in 0..<AppConstants.processAncestryMaxDepth {
            guard current > AppConstants.launchdPID, visited.insert(current).inserted else { return nil }
            if isApp(current) { return current }
            guard let next = parent(current) else { return nil }
            current = next
        }
        return nil
    }
}
