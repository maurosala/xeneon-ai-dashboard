import Foundation

/// Finds the `codex` executable without asking a login shell for PATH: `CODEX_BINARY`, then `~/.local/bin/codex`,
/// Homebrew, `/usr/local/bin`, and the copies bundled in ChatGPT.app and Codex.app. Only executable files count.
/// `nil` means not installed.
public enum CodexBinaryLocator {
    public static func locate() -> URL? {
        locate(
            environment: ProcessInfo.processInfo.environment,
            home: FileManager.default.homeDirectoryForCurrentUser,
            isExecutable: { FileManager.default.isExecutableFile(atPath: $0) }
        )
    }

    static func locate(environment: [String: String], home: URL, isExecutable: (String) -> Bool) -> URL? {
        let override = environment[CodexAppServerKeys.binaryEnvironmentKey].flatMap { $0.isEmpty ? nil : $0 }
        let candidates = [override].compactMap { $0 }
            + [home.appendingPathComponent(CodexAppServerKeys.userBinaryPath).path]
            + CodexAppServerKeys.systemBinaryPaths
        return candidates.first(where: isExecutable).map { URL(fileURLWithPath: $0) }
    }
}
