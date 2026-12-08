import Foundation

/// One read of `claude agents --json --all` with the polling deadline and output cap.
public enum ClaudeAgentsReader {
    public static func read(executable: URL) async -> Result<[ClaudeAgentEntry], Error> {
        let result = await ProcessRunner.run(
            executable: executable, arguments: ClaudeAgentsKeys.arguments,
            timeout: AppConstants.claudeAgentsTimeout, outputLimit: AppConstants.claudeAgentsOutputLimit
        )
        return Result { try ClaudeAgentsDecoder.decode(result) }
    }
}
