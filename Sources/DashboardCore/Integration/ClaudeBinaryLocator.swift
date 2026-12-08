import Foundation

/// Finds the `claude` executable without asking a login shell for PATH: `CLAUDE_BINARY`, then `~/.local/bin/claude`,
/// `/opt/homebrew/bin/claude`, `/usr/local/bin/claude`. Only executable files count. `nil` means not installed.
public enum ClaudeBinaryLocator {
    public static func locate() -> URL? {
        locate(
            environment: ProcessInfo.processInfo.environment,
            home: FileManager.default.homeDirectoryForCurrentUser,
            isExecutable: { FileManager.default.isExecutableFile(atPath: $0) }
        )
    }

    static func locate(environment: [String: String], home: URL, isExecutable: (String) -> Bool) -> URL? {
        let override = environment[ClaudeAgentsKeys.binaryEnvironmentKey].flatMap { $0.isEmpty ? nil : $0 }
        let candidates = [override].compactMap { $0 }
            + [home.appendingPathComponent(ClaudeAgentsKeys.userBinaryPath).path]
            + ClaudeAgentsKeys.systemBinaryPaths
        return candidates.first(where: isExecutable).map { URL(fileURLWithPath: $0) }
    }
}
