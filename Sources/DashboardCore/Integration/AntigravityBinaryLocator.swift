import Foundation

/// Finds the `agy` executable without asking a login shell for PATH: `AGY_BINARY`, then Homebrew, `/usr/local/bin`
/// and `~/.local/bin/agy`. Only executable files count. `nil` means not installed.
public enum AntigravityBinaryLocator {
    public static func locate() -> URL? {
        locate(
            environment: ProcessInfo.processInfo.environment,
            home: FileManager.default.homeDirectoryForCurrentUser,
            isExecutable: { FileManager.default.isExecutableFile(atPath: $0) }
        )
    }

    static func locate(environment: [String: String], home: URL, isExecutable: (String) -> Bool) -> URL? {
        let override = environment[AntigravityCLIKeys.binaryEnvironmentKey].flatMap { $0.isEmpty ? nil : $0 }
        let candidates = [override].compactMap { $0 }
            + AntigravityCLIKeys.systemBinaryPaths
            + [home.appendingPathComponent(AntigravityCLIKeys.userBinaryPath).path]
        return candidates.first(where: isExecutable).map { URL(fileURLWithPath: $0) }
    }
}
