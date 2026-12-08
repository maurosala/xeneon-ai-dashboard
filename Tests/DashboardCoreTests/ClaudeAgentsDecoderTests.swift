import Foundation
import Testing
@testable import DashboardCore

struct ClaudeAgentsDecoderTests {
    private func fixture() throws -> Data {
        let url = try #require(
            Bundle.module.url(forResource: "agents-2.1.339", withExtension: "json", subdirectory: "Fixtures/claude")
        )
        return try Data(contentsOf: url)
    }

    @Test func decodesRealFixture() throws {
        let entries = try ClaudeAgentsDecoder.decode(try fixture())

        #expect(entries.count == 5)
        let first = try #require(entries.first)
        #expect(first.sessionId == "00000000-0000-4000-8000-000000000001")
        #expect(first.name == "session-1")
        #expect(first.status == .idle)
        #expect(first.pid == 40001)
        #expect(first.cwd == "/Users/example/dev/project-a")
        #expect(first.kind == "interactive")
        #expect(first.startedAt == Date(timeIntervalSince1970: 1_796_731_200))
        #expect(first.state == nil)
        #expect(first.id == nil)
        #expect(first.waitingFor == nil)
        #expect(entries.map(\.status) == [.idle, .idle, .idle, .busy, .idle])
    }

    @Test func unknownStatusIsUnknownNotError() throws {
        let json = #"""
        [{"pid":1,"sessionId":"a","status":"pondering","futureField":{"x":1}},
         {"id":"bg-1","kind":"background","state":"hibernating"},
         {"sessionId":"b","status":"waiting","waitingFor":"telepathy"}]
        """#
        let entries = try ClaudeAgentsDecoder.decode(Data(json.utf8))

        #expect(entries.map(\.status) == [.unknown, nil, .waiting])
        #expect(entries[1].state == .unknown)
        #expect(entries[2].waitingFor == .unknown)
    }

    @Test func decodesWaitingForAndBackgroundEntries() throws {
        let json = #"""
        [{"sessionId":"p","status":"waiting","waitingFor":"permission prompt"},
         {"sessionId":"s","status":"waiting","waitingFor":"sandbox request"},
         {"sessionId":"w","status":"waiting","waitingFor":"worker request"},
         {"sessionId":"i","status":"waiting","waitingFor":"input needed"},
         {"sessionId":"d","status":"waiting","waitingFor":"dialog open"},
         {"id":"bg-7","kind":"background","state":"done","cwd":"/tmp/x"}]
        """#
        let entries = try ClaudeAgentsDecoder.decode(Data(json.utf8))

        #expect(entries.prefix(5).map(\.waitingFor) == [
            .permissionPrompt, .sandboxRequest, .workerRequest, .inputNeeded, .dialogOpen,
        ])
        #expect(entries[5].id == "bg-7")
        #expect(entries[5].state == .done)
        #expect(entries[5].kind == "background")
    }

    @Test func wrongFieldTypesAreDroppedNotFatal() throws {
        let json = #"[{"pid":"many","sessionId":7,"startedAt":"yesterday","status":"busy"}, 42]"#
        let entries = try ClaudeAgentsDecoder.decode(Data(json.utf8))

        #expect(entries.count == 1)
        #expect(entries[0].pid == nil)
        #expect(entries[0].sessionId == nil)
        #expect(entries[0].startedAt == nil)
        #expect(entries[0].status == .busy)
    }

    @Test func nonArrayOrGarbageIsUnsupported() {
        #expect(throws: ClaudeAgentsError.unsupportedFormat) { try ClaudeAgentsDecoder.decode(Data(#"{"a":1}"#.utf8)) }
        #expect(throws: ClaudeAgentsError.unsupportedFormat) { try ClaudeAgentsDecoder.decode(Data("not json".utf8)) }
        #expect(throws: ClaudeAgentsError.unsupportedFormat) { try ClaudeAgentsDecoder.decode(Data()) }
    }

    @Test func emptyArrayIsAValidEmptyList() throws {
        #expect(try ClaudeAgentsDecoder.decode(Data("[]".utf8)).isEmpty)
    }

    @Test func processFailuresAreErrorsNeverAnEmptyList() throws {
        func run(status: Int32 = 0, stdout: String = "[]", timedOut: Bool = false, truncated: Bool = false) -> ProcessResult {
            ProcessResult(status: status, stdout: Data(stdout.utf8), stderr: Data(), timedOut: timedOut, truncated: truncated)
        }

        #expect(throws: ClaudeAgentsError.timedOut) { try ClaudeAgentsDecoder.decode(run(status: 15, timedOut: true)) }
        #expect(throws: ClaudeAgentsError.exitStatus(1)) { try ClaudeAgentsDecoder.decode(run(status: 1)) }
        #expect(throws: ClaudeAgentsError.outputTooLarge) { try ClaudeAgentsDecoder.decode(run(stdout: "[{", truncated: true)) }
        #expect(throws: ClaudeAgentsError.unsupportedFormat) { try ClaudeAgentsDecoder.decode(run(stdout: "oops")) }
        #expect(try ClaudeAgentsDecoder.decode(run(stdout: #"[{"sessionId":"a","status":"busy"}]"#)).count == 1)
    }
}
