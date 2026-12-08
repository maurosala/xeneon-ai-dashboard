import Foundation
import Testing
@testable import DashboardCore

/// `fake-app-server.sh` in one mode, with its own log file. Launched through `/usr/bin/env` (which execs `/bin/sh`,
/// keeping the pid), so each test sets its own `FAKE_MODE` without touching this process's environment. Every
/// connection made from one `FakeAppServer` appends to the same log, so a test can count the processes it started.
struct FakeAppServer {
    let mode: String
    let log: URL
    let script: URL

    init(_ mode: String) throws {
        self.mode = mode
        log = FileManager.default.temporaryDirectory.appendingPathComponent("fake-app-server-\(UUID().uuidString).log")
        script = try #require(
            Bundle.module.url(forResource: "fake-app-server", withExtension: "sh", subdirectory: "Fixtures/codex")
        )
    }

    func connection(requestTimeout: TimeInterval = 5) -> CodexAppServerConnection {
        CodexAppServerConnection(
            executable: URL(fileURLWithPath: "/usr/bin/env"),
            arguments: ["FAKE_MODE=\(mode)", "FAKE_LOG=\(log.path)", "/bin/sh", script.path],
            requestTimeout: requestTimeout
        )
    }

    var lines: [String] {
        let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        return text.split(separator: "\n").map(String.init)
    }

    /// Polls the log until a line contains every fragment; bounded so a missing line fails instead of hanging.
    func waitForLine(containing fragments: [String], within seconds: TimeInterval = 5) async -> String? {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if let line = lines.first(where: { line in fragments.allSatisfy(line.contains) }) { return line }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return nil
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: log)
    }
}
