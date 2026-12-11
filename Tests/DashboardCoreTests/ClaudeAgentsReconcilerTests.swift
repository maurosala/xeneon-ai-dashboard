import Foundation
import Testing
@testable import DashboardCore

struct ClaudeAgentsReconcilerTests {
    private let now = Date(timeIntervalSince1970: 1_796_740_000)
    private let started = Date(timeIntervalSince1970: 1_796_730_000)

    private func interactive(
        _ sessionId: String, _ status: ClaudeAgentStatus, waitingFor: ClaudeAgentWaitingFor? = nil, pid: Int32 = 100
    ) -> ClaudeAgentEntry {
        ClaudeAgentEntry(
            pid: pid, cwd: "/Users/example/dev/\(sessionId)", kind: "interactive", startedAt: started,
            sessionId: sessionId, name: "name-\(sessionId)", status: status, waitingFor: waitingFor
        )
    }

    private func background(_ id: String, _ state: ClaudeAgentTaskState) -> ClaudeAgentEntry {
        ClaudeAgentEntry(cwd: "/tmp/\(id)", kind: "background", state: state, id: id)
    }

    private func reconcile(_ entries: [ClaudeAgentEntry], previous: [String: SessionSnapshot] = [:], at date: Date? = nil)
        -> [String: SessionSnapshot] {
        ClaudeAgentsReconciler.reconcile(previous: previous, entries: entries, now: date ?? now)
    }

    /// The background command flag of a read reaches the snapshot; a process that left the list clears it.
    @Test func carriesTheBackgroundCommandFlagUntilTheProcessIsGone() {
        var entry = interactive("s", .idle)
        entry.hasBackgroundCommand = true
        let first = reconcile([entry])
        #expect(first["s"]?.runsBackgroundCommand == true)
        let quiet = reconcile([interactive("s", .idle)], previous: first)
        #expect(quiet["s"]?.runsBackgroundCommand != true)
        let gone = reconcile([], previous: first, at: now.addingTimeInterval(5))
        #expect(gone["s"]?.runsBackgroundCommand != true)
    }

    @Test func mapsStatusAndStateTable() {
        let result = reconcile([
            interactive("busy", .busy), interactive("idle", .idle), interactive("odd", .unknown),
            background("w", .working), background("b", .blocked), background("d", .done),
            background("f", .failed), background("s", .stopped), background("u", .unknown),
        ])

        #expect(result["busy"]?.state == .working(since: now))
        #expect(result["idle"]?.state == .idle(since: now))
        #expect(result["odd"]?.state == .unknown(since: now))
        #expect(result["w"]?.state == .working(since: now))
        #expect(result["b"]?.state == .waiting(.permission, since: now))
        #expect(result["d"]?.state == .ready(since: now))
        #expect(result["f"]?.state == .failed(since: now))
        #expect(result["s"]?.state == .idle(since: now))
        #expect(result["u"]?.state == .unknown(since: now))
    }

    @Test func waitingForMapsToApprovalOrAnswer() {
        let reasons: [(ClaudeAgentWaitingFor, WaitReason)] = [
            (.permissionPrompt, .permission), (.sandboxRequest, .sandbox), (.workerRequest, .permission),
            (.inputNeeded, .question), (.dialogOpen, .dialog),
        ]
        for (waitingFor, reason) in reasons {
            let result = reconcile([interactive("s", .waiting, waitingFor: waitingFor)])
            #expect(result["s"]?.state == .waiting(reason, since: now))
        }
        #expect(WaitReason.permission.isApproval && WaitReason.sandbox.isApproval)
        #expect(!WaitReason.question.isApproval && !WaitReason.dialog.isApproval)

        // `waiting` is evidence the session is blocked on the user; only the reason is missing: an answer is awaited.
        let unknown = reconcile([interactive("s", .waiting, waitingFor: .unknown)])
        #expect(unknown["s"]?.state == .waiting(.question, since: now))
        let absent = reconcile([interactive("s", .waiting)])
        #expect(absent["s"]?.state == .waiting(.question, since: now))
    }

    @Test func carriesProcessNameAndCwd() throws {
        let snapshot = try #require(reconcile([interactive("abc", .busy, pid: 4242)])["abc"])

        #expect(snapshot.provider == .claude)
        #expect(snapshot.sessionId == "abc")
        #expect(snapshot.project == "abc")
        #expect(snapshot.name == "name-abc")
        #expect(snapshot.cwd == "/Users/example/dev/abc")
        #expect(snapshot.pid == 4242)
        #expect(snapshot.liveness == .processAlive(pid: 4242, startedAt: started))
        #expect(snapshot.freshness == .fresh)
    }

    @Test func sinceIsKeptWhileTheStateDoesNotChange() {
        let first = reconcile([interactive("s", .busy)])
        let second = reconcile([interactive("s", .busy)], previous: first, at: now.addingTimeInterval(10))
        let third = reconcile([interactive("s", .idle)], previous: second, at: now.addingTimeInterval(20))

        #expect(second["s"]?.state == .working(since: now))
        #expect(third["s"]?.state == .idle(since: now.addingTimeInterval(20)))
    }

    @Test func missingFromValidOutputBecomesNoProcess() {
        let first = reconcile([interactive("gone", .busy), interactive("stays", .idle)])
        let later = now.addingTimeInterval(5)
        let second = reconcile([interactive("stays", .idle)], previous: first, at: later)

        #expect(second["gone"]?.liveness == .noProcess(since: later))
        #expect(second["gone"]?.state == .idle(since: later))
        #expect(second["stays"]?.liveness == .processAlive(pid: 100, startedAt: started))

        let third = reconcile([], previous: second, at: later.addingTimeInterval(60))
        #expect(third["gone"]?.liveness == .noProcess(since: later))
    }

    @Test func noProcessSessionDropsOutAfterRetention() {
        let first = reconcile([interactive("gone", .idle)])
        let dead = reconcile([], previous: first, at: now)
        let justBefore = reconcile([], previous: dead, at: now.addingTimeInterval(AppConstants.deadSessionRetention - 1))
        let after = reconcile([], previous: dead, at: now.addingTimeInterval(AppConstants.deadSessionRetention))

        #expect(justBefore["gone"] != nil)
        #expect(after["gone"] == nil)
    }

    @Test func errorKeepsLastListAsStale() {
        let lastRead = now
        let first = reconcile([interactive("a", .busy), interactive("b", .waiting, waitingFor: .inputNeeded)])
        let stale = ClaudeAgentsReconciler.markStale(previous: first, lastReceivedAt: lastRead, now: now)

        #expect(Set(stale.keys) == ["a", "b"])
        #expect(stale.values.allSatisfy { $0.freshness == .stale(lastReceivedAt: lastRead) })
        #expect(stale["a"]?.state == first["a"]?.state)
        #expect(stale["a"]?.liveness == first["a"]?.liveness)

        let staleAgain = ClaudeAgentsReconciler.markStale(
            previous: stale, lastReceivedAt: now.addingTimeInterval(30), now: now.addingTimeInterval(30)
        )
        #expect(staleAgain["a"]?.freshness == .stale(lastReceivedAt: lastRead))

        let recovered = reconcile([interactive("a", .busy)], previous: staleAgain, at: now.addingTimeInterval(60))
        #expect(recovered["a"]?.freshness == .fresh)
    }

    @Test func staleSnapshotsDropOutAfterRetentionFromTheLastValidRead() throws {
        let first = reconcile([interactive("w", .waiting, waitingFor: .permissionPrompt), interactive("b", .busy)])
        let retention = AppConstants.deadSessionRetention
        let justBefore = ClaudeAgentsReconciler.markStale(
            previous: first, lastReceivedAt: now, now: now.addingTimeInterval(retention - 1)
        )
        #expect(Set(justBefore.keys) == ["w", "b"])

        let after = ClaudeAgentsReconciler.markStale(previous: justBefore, lastReceivedAt: now, now: now.addingTimeInterval(retention))
        #expect(after.isEmpty)
        #expect(ClaudeAgentsReconciler.isExpired(try #require(justBefore["w"]), at: now.addingTimeInterval(retention)))
    }

    @Test func expiredStaleSnapshotIsNotRevivedByTheNextValidRead() {
        let first = reconcile([interactive("gone", .waiting, waitingFor: .permissionPrompt), interactive("back", .busy)])
        let stale = ClaudeAgentsReconciler.markStale(previous: first, lastReceivedAt: now, now: now)
        let later = now.addingTimeInterval(AppConstants.deadSessionRetention + 60)

        let recovered = reconcile([interactive("back", .idle)], previous: stale, at: later)

        #expect(recovered["gone"] == nil)
        #expect(recovered["back"]?.state == .idle(since: later))
        #expect(recovered["back"]?.freshness == .fresh)
    }

    @Test func firstSeenWaitingIsMarkedObservedOnly() {
        let observed = reconcile([interactive("s", .waiting, waitingFor: .permissionPrompt)])
        #expect(observed["s"]?.waitObservedOnly == true)
        let continued = reconcile(
            [interactive("s", .waiting, waitingFor: .permissionPrompt)], previous: observed, at: now.addingTimeInterval(2)
        )
        #expect(continued["s"]?.waitObservedOnly == true)
        #expect(continued["s"]?.state == .waiting(.permission, since: now))

        let busy = reconcile([interactive("t", .busy)])
        let seenStarting = reconcile(
            [interactive("t", .waiting, waitingFor: .permissionPrompt)], previous: busy, at: now.addingTimeInterval(2)
        )
        #expect(seenStarting["t"]?.waitObservedOnly == false)
        #expect(reconcile([interactive("u", .busy)])["u"]?.waitObservedOnly == false)
    }

    @Test func pidReuseWithDifferentStartIsANewProcess() throws {
        let anonymous = ClaudeAgentEntry(pid: 777, startedAt: started, status: .busy)
        let first = reconcile([anonymous])
        let firstKey = try #require(first.keys.first)

        let reused = ClaudeAgentEntry(pid: 777, startedAt: started.addingTimeInterval(3600), status: .idle)
        let later = now.addingTimeInterval(5)
        let second = reconcile([reused], previous: first, at: later)

        #expect(second.count == 2)
        #expect(second[firstKey]?.liveness == .noProcess(since: later))
        let newKey = try #require(second.keys.first { $0 != firstKey })
        #expect(second[newKey]?.liveness == .processAlive(pid: 777, startedAt: started.addingTimeInterval(3600)))
        #expect(second[newKey]?.state == .idle(since: later))
    }

    @Test func resumedSessionInANewProcessKeepsItsIdentity() {
        let first = reconcile([interactive("s", .idle, pid: 100)])
        var resumed = interactive("s", .idle, pid: 200)
        resumed.startedAt = started.addingTimeInterval(60)
        let second = reconcile([resumed], previous: first, at: now.addingTimeInterval(5))

        #expect(second.count == 1)
        #expect(second["s"]?.liveness == .processAlive(pid: 200, startedAt: started.addingTimeInterval(60)))
        #expect(second["s"]?.state == .idle(since: now))
    }

    @Test func identityFallsBackToBackgroundIdAndSkipsAnonymousEntries() {
        let result = reconcile([background("bg-1", .working), ClaudeAgentEntry(status: .busy)])

        #expect(Array(result.keys) == ["bg-1"])
        #expect(result["bg-1"]?.liveness == .unknown)
        #expect(result["bg-1"]?.project == "bg-1")
    }
}
