import Foundation
import Testing
@testable import DashboardCore

@Suite struct ClaudeRequestExtractorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(
            forResource: name, withExtension: "json", subdirectory: "Fixtures/claude/hook-stdin"))
        return try Data(contentsOf: url)
    }

    private func stdin(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["session_id": "s1"].merging(object) { $1 })
    }

    @Test func askUserQuestionKeepsQuestionsHeadersOptionsMultiSelect() throws {
        let request = try #require(ClaudeRequestExtractor.request(
            event: "PreToolUse", stdin: fixture("pre-tool-ask-user-question"), now: now))
        #expect(request.kind == .question)
        #expect(request.sessionKey == "claude:33333333-cccc-4ddd-8eee-000000000003")
        #expect(request.observedAt == now)
        #expect(request.toolName == "AskUserQuestion")
        #expect(request.questions == [
            RequestQuestion(header: "Database", question: "Which database should the service use?",
                            options: ["PostgreSQL", "SQLite"], multiSelect: false),
            RequestQuestion(header: "Extras", question: "Which extras do you want?",
                            options: ["Metrics", "Tracing", "Docs"], multiSelect: true),
        ])
        #expect(request.text == nil)
    }

    @Test func exitPlanModeKeepsPlan() throws {
        let request = try #require(ClaudeRequestExtractor.request(
            event: "PermissionRequest", stdin: fixture("permission-request-exit-plan-mode"), now: now))
        #expect(request.kind == .plan)
        #expect(request.text == "# Plan\n\n1. Add the parser\n2. Add the tests")
    }

    @Test func bashPermissionSummarisesCommand() throws {
        let request = try #require(ClaudeRequestExtractor.request(
            event: "PermissionRequest", stdin: fixture("permission-request-bash"), now: now))
        #expect(request.kind == .permission)
        #expect(request.toolName == "Bash")
        #expect(request.text == "rm -rf ./build && swift build")
    }

    @Test func mcpPermissionHasToolOnly() throws {
        let data = try stdin(["tool_name": "mcp__x__y", "tool_input": ["opaque": "v", "count": 3]])
        let request = try #require(ClaudeRequestExtractor.request(event: "PermissionRequest", stdin: data, now: now))
        #expect(request.kind == .permission)
        #expect(request.toolName == "mcp__x__y")
        #expect(request.text == nil)
    }

    @Test func elicitationNotificationKeepsMessage() throws {
        let request = try #require(ClaudeRequestExtractor.request(
            event: "Notification", stdin: fixture("notification-elicitation"), now: now))
        #expect(request.kind == .notification)
        #expect(request.text == "The server asks for your API region")
    }

    @Test func authSuccessNotificationGivesNothing() throws {
        for type in ["auth_success", "idle_prompt", "agent_completed", "quota_auto_resume_fired", "plugin_notification"] {
            let data = try stdin(["notification_type": type, "message": "m"])
            #expect(ClaudeRequestExtractor.request(event: "Notification", stdin: data, now: now) == nil, "\(type)")
        }
        let untyped = try stdin(["message": "Claude needs your permission"])
        #expect(ClaudeRequestExtractor.request(event: "Notification", stdin: untyped, now: now)?.kind == .notification)
    }

    @Test func stopFailureKeepsCategoryAndDetails() throws {
        let request = try #require(ClaudeRequestExtractor.request(
            event: "StopFailure", stdin: fixture("stop-failure-rate-limit"), now: now))
        #expect(request.kind == .failure)
        #expect(request.failure == .rateLimit)
        #expect(request.text == "429 Too Many Requests")

        let unknown = try stdin(["error": "something_new"])
        #expect(ClaudeRequestExtractor.request(event: "StopFailure", stdin: unknown, now: now)?.failure == .unknown)
        #expect(try JSONDecoder().decode(StopFailureKind.self, from: Data("\"something_new\"".utf8)) == .unknown)
        #expect(StopFailureKind.allCases.count == 11)
    }

    @Test func otherPreToolUseGivesNothing() throws {
        let bash = try stdin(["tool_name": "Bash", "tool_input": ["command": "ls"]])
        #expect(ClaudeRequestExtractor.request(event: "PreToolUse", stdin: bash, now: now) == nil)
        for event in ["Stop", "PostToolUse", "SessionStart", "Unknown"] {
            let data = try fixture("pre-tool-ask-user-question")
            #expect(ClaudeRequestExtractor.request(event: event, stdin: data, now: now) == nil, "\(event)")
        }
    }

    @Test func boundsAreApplied() throws {
        let option = ["label": String(repeating: "o", count: 200)]
        let questions = (1...6).map { index -> [String: Any] in
            ["question": "q\(index)", "header": "a\nb", "options": (1...9).map { _ in option }]
        }
        let data = try stdin(["tool_name": "AskUserQuestion", "tool_input": ["questions": questions]])
        let request = try #require(ClaudeRequestExtractor.request(event: "PreToolUse", stdin: data, now: now))
        #expect(request.questions.count == 4)
        #expect(request.questions[0].options.count == 6)
        #expect(request.questions[0].header == "a b")
        #expect(request.questions[0].options[0] == String(repeating: "o", count: 120) + "…")

        let plan = try stdin(["tool_name": "ExitPlanMode", "tool_input": ["plan": String(repeating: "p", count: 10_000)]])
        let planRequest = try #require(ClaudeRequestExtractor.request(event: "PermissionRequest", stdin: plan, now: now))
        #expect(planRequest.text == String(repeating: "p", count: 4_000) + "…")

        let message = try stdin(["message": String(repeating: "m", count: 400) + "\nx"])
        #expect(ClaudeRequestExtractor.request(event: "Notification", stdin: message, now: now)?.text?.count == 301)
    }

    @Test func oversizedOrInvalidStdinGivesNothing() throws {
        let huge = Data(count: AppConstants.hookStdinLimit + 1)
        #expect(ClaudeRequestExtractor.request(event: "StopFailure", stdin: huge, now: now) == nil)
        #expect(ClaudeRequestExtractor.request(event: "StopFailure", stdin: Data("nope".utf8), now: now) == nil)
        #expect(ClaudeRequestExtractor.request(event: "StopFailure", stdin: Data("[1]".utf8), now: now) == nil)
        let noSession = try JSONSerialization.data(withJSONObject: ["error": "rate_limit"])
        #expect(ClaudeRequestExtractor.request(event: "StopFailure", stdin: noSession, now: now) == nil)
        let wrongTypes = try stdin(["tool_name": "AskUserQuestion", "tool_input": ["questions": "x"]])
        #expect(ClaudeRequestExtractor.request(event: "PreToolUse", stdin: wrongTypes, now: now) == nil)
    }

    @Test func codableRoundTrip() throws {
        let request = try #require(ClaudeRequestExtractor.request(
            event: "PreToolUse", stdin: fixture("pre-tool-ask-user-question"), now: now))
        let decoded = try JSONDecoder().decode(RequestText.self, from: JSONEncoder().encode(request))
        #expect(decoded == request)
    }

    @Test func subagentHookGivesNothing() throws {
        let questions: [[String: Any]] = [["question": "q", "options": [["label": "a"]]]]
        let calls: [(String, [String: Any])] = [
            ("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "ls"]]),
            ("PreToolUse", ["tool_name": "AskUserQuestion", "tool_input": ["questions": questions]]),
            ("Notification", ["notification_type": "permission_prompt", "message": "m"]),
        ]
        for (event, fields) in calls {
            let data = try stdin(fields.merging(["agent_id": "agent-1"]) { $1 })
            #expect(ClaudeRequestExtractor.request(event: event, stdin: data, now: now) == nil, "\(event)")
            let main = try stdin(fields.merging(["agent_id": ""]) { $1 })
            #expect(ClaudeRequestExtractor.request(event: event, stdin: main, now: now) != nil, "\(event) main")
        }
    }
}
