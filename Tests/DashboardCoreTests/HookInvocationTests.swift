import Foundation
import Testing
@testable import DashboardCore

struct HookInvocationTests {
    @Test func parsesTheLegacyAndTheProviderForms() {
        #expect(HookInvocation.parse(["hook", "Stop"]) == HookInvocation(provider: .claude, event: "Stop"))
        #expect(HookInvocation.parse(["hook", "claude", "Stop"]) == HookInvocation(provider: .claude, event: "Stop"))
        #expect(HookInvocation.parse(["hook", "codex", "Stop"]) == HookInvocation(provider: .codex, event: "Stop"))
    }

    @Test func missingEventIsNil() {
        #expect(HookInvocation.parse(["hook"]) == nil)
        #expect(HookInvocation.parse(["hook", "codex"]) == nil)
        #expect(HookInvocation.parse([]) == nil)
    }

    @Test func onlyCodexStopAndSubagentStopPrintAnEmptyObject() {
        let empty = Data("{}\n".utf8)
        for event in CodexHookEvent.allCases {
            let expected = [CodexHookEvent.stop, .subagentStop].contains(event) ? empty : Data()
            #expect(HookInvocation(provider: .codex, event: event.rawValue).responseBody == expected, "\(event)")
        }
        #expect(HookInvocation(provider: .claude, event: "Stop").responseBody.isEmpty)
        #expect(HookInvocation(provider: .codex, event: "Unknown").responseBody.isEmpty)
    }

    @Test func newClaudeEventsPrintNothing() {
        for event in ["PermissionRequest", "StopFailure"] {
            #expect(HookInvocation.parse(["hook", event]) == HookInvocation(provider: .claude, event: event))
            #expect(HookInvocation(provider: .claude, event: event).responseBody.isEmpty, "\(event)")
        }
    }

    @Test func codexEventsAreThePascalCaseTen() {
        #expect(CodexHookEvent.allCases.map(\.rawValue) == [
            "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse",
            "PermissionRequest", "Stop", "Interrupt", "SubagentStart", "SubagentStop",
        ])
    }
}
