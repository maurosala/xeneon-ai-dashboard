import Foundation
import Testing
@testable import DashboardCore

struct SessionStateDecodingTests {
    private let t0 = Date(timeIntervalSince1970: 1_796_000_000)

    /// Exact JSON the pre-v2 code wrote for a machine holding one stopped session (`waiting(finished)`).
    private let legacyFinishedFile = """
    {"entries":{"claude:s1":{"lastEventAt":817692800,"state":{"waiting":{"_0":"finished","since":817692800}},\
    "sessionId":"s1","provider":"claude","project":"p"}},"endedAt":{}}
    """

    @Test func oldSavedFinishedWaitDecodesAsReady() throws {
        let machine = try JSONDecoder().decode(SessionStateMachine.self, from: Data(legacyFinishedFile.utf8))
        let since = Date(timeIntervalSinceReferenceDate: 817_692_800)
        let snapshot = machine.snapshots(at: since.addingTimeInterval(60)).first
        #expect(snapshot?.state == .ready(since: since))
    }

    @Test func oldSavedWaitingAndWorkingKeepTheirMeaning() throws {
        let decoder = JSONDecoder()
        let permission = try decoder.decode(SessionState.self, from: Data(#"{"waiting":{"_0":"permission","since":5}}"#.utf8))
        let working = try decoder.decode(SessionState.self, from: Data(#"{"working":{"since":5}}"#.utf8))
        let idle = try decoder.decode(SessionState.self, from: Data(#"{"idle":{"since":5}}"#.utf8))
        let since = Date(timeIntervalSinceReferenceDate: 5)
        #expect(permission == .waiting(.permission, since: since))
        #expect(working == .working(since: since))
        #expect(idle == .idle(since: since))
    }

    @Test func everyStateRoundTrips() throws {
        let states: [SessionState] = [
            .waiting(.permission, since: t0), .waiting(.question, since: t0), .waiting(.sandbox, since: t0),
            .waiting(.dialog, since: t0), .waiting(.plan, since: t0), .working(since: t0), .ready(since: t0), .idle(since: t0),
            .failed(since: t0), .unknown(since: t0),
        ]
        for state in states {
            let data = try JSONEncoder().encode(state)
            #expect(try JSONDecoder().decode(SessionState.self, from: data) == state)
        }
    }

    @Test func planWaitRoundTrips() throws {
        let machine = SessionStateMachine.planWaiting(at: t0)
        let decoded = try JSONDecoder().decode(SessionStateMachine.self, from: JSONEncoder().encode(machine))
        #expect(decoded.snapshots(at: t0.addingTimeInterval(1)).first?.state == .waiting(.plan, since: t0))
        let state = try JSONDecoder().decode(SessionState.self, from: Data(#"{"waiting":{"_0":"plan","since":5}}"#.utf8))
        #expect(state == .waiting(.plan, since: Date(timeIntervalSinceReferenceDate: 5)))
    }

    @Test func unknownWaitReasonFailsToDecode() {
        let json = Data(#"{"waiting":{"_0":"bogus","since":5}}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(SessionState.self, from: json) }
    }

    @Test func providerRawValuesUnchanged() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(Provider.self, from: Data(#""claude""#.utf8)) == .claude)
        #expect(try decoder.decode(Provider.self, from: Data(#""codex""#.utf8)) == .codex)
        #expect(try decoder.decode(Provider.self, from: Data(#""antigravity""#.utf8)) == .antigravity)
        #expect(Provider.antigravity.rawValue == "antigravity")
    }
}

private extension SessionStateMachine {
    static func planWaiting(at date: Date) -> SessionStateMachine {
        var machine = SessionStateMachine()
        machine.apply(SessionEvent(provider: .claude, sessionId: "s", project: "p", timestamp: date, kind: .notification(.plan)))
        return machine
    }
}
