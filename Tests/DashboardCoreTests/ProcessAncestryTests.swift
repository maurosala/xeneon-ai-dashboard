import Testing
@testable import DashboardCore

/// A fake process table: pid → parent pid, plus the pids that are apps.
private struct ProcessTable {
    let parents: [Int32: Int32]
    let apps: Set<Int32>

    func host(of pid: Int32) -> Int32? {
        ProcessAncestry.hostApplication(for: pid, parent: { parents[$0] }, isApp: { apps.contains($0) })
    }
}

@Test func walksToFirstAppAncestor() {
    // claude (500) → zsh (400) → login (300) → Terminal (200) → launchd (1); an outer app (100) is never reached.
    let table = ProcessTable(parents: [500: 400, 400: 300, 300: 200, 200: 1, 100: 1], apps: [200, 100])
    #expect(table.host(of: 500) == 200)
    #expect(table.host(of: 200) == 200, "a pid that is itself an app is its own host")
}

@Test func stopsAtLaunchd() {
    // Even if launchd (1) or the kernel (0) passed the app test, the walk never returns them.
    let table = ProcessTable(parents: [500: 400, 400: 1, 600: 0], apps: [1, 0])
    #expect(table.host(of: 500) == nil)
    #expect(table.host(of: 600) == nil)
    #expect(table.host(of: 1) == nil)
    #expect(table.host(of: 0) == nil)
}

@Test func unknownParentEndsTheWalk() {
    let table = ProcessTable(parents: [500: 400], apps: [])
    #expect(table.host(of: 500) == nil)
}

@Test func cycleSafe() {
    let table = ProcessTable(parents: [500: 400, 400: 300, 300: 500, 700: 700], apps: [])
    #expect(table.host(of: 500) == nil)
    #expect(table.host(of: 700) == nil, "a process that is its own parent")
}

@Test func deepChainsStopAtTheMaximumDepth() {
    let depth = Int32(AppConstants.processAncestryMaxDepth)
    // 1000 → 1001 → …: the depth-th process examined is 1000 + depth - 1; the next one is past the limit.
    let chain = Dictionary(uniqueKeysWithValues: (0...depth + 1).map { (1000 + $0, 1001 + $0) })
    let beyond = ProcessTable(parents: chain, apps: [1000 + depth])
    #expect(beyond.host(of: 1000) == nil)
    let within = ProcessTable(parents: chain, apps: [1000 + depth - 1])
    #expect(within.host(of: 1000) == 1000 + depth - 1)
}
