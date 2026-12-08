import DashboardCore
import Foundation

// Called by Claude Code hooks and status line. `hook` and `statusline` always exit 0 and never
// write anything but the relayed status line to stdout: a broken dashboard must not break Claude Code.

signal(SIGPIPE, SIG_IGN)

let paths = SourcePaths.resolved()
let arguments = Array(CommandLine.arguments.dropFirst())
let usage = HookCommandCopy.usage

func readStandardInput() -> Data {
    (try? FileHandle.standardInput.readToEnd()) ?? Data()
}

/// One byte over the limit tells the recorder the input was too long. The rest is read and dropped, so the
/// calling agent never gets a broken pipe.
func readHookInput() -> Data {
    let input = FileHandle.standardInput
    let data = (try? input.read(upToCount: AppConstants.hookStdinLimit + 1)) ?? Data()
    if data.count > AppConstants.hookStdinLimit {
        while let chunk = try? input.read(upToCount: AppConstants.hookStdinLimit), !chunk.isEmpty {}
    }
    return data
}

func warn(_ message: String) {
    try? FileHandle.standardError.write(contentsOf: Data((message + "\n").utf8))
}

/// Path written into settings.json: the real location of this executable.
func hookBinaryPath() -> String? {
    Bundle.main.executableURL?.resolvingSymlinksInPath().path
}

func runSettingsCommand(_ action: (SourcePaths, String) throws -> Void) -> Int32 {
    guard let binary = hookBinaryPath() else {
        warn("cannot determine the edge-dashboard-hook path")
        return EX_SOFTWARE
    }
    do {
        try action(paths, binary)
        return EXIT_SUCCESS
    } catch {
        warn("\(error)")
        return EX_SOFTWARE
    }
}

switch arguments.first {
case ClaudeIntegrationKeys.hookSubcommand:
    if let invocation = HookInvocation.parse(arguments) {
        let input = readHookInput()
        do {
            try HookEventRecorder.record(provider: invocation.provider, event: invocation.event, stdin: input, paths: paths)
        } catch { warn("\(error)") }
        try? FileHandle.standardOutput.write(contentsOf: invocation.responseBody)
    } else {
        warn(usage)
    }
    exit(EXIT_SUCCESS)

case ClaudeIntegrationKeys.statusLineSubcommand:
    let input = readStandardInput()
    do { try StatusLineRelay.saveLimits(statusLineInput: input, paths: paths) } catch { warn("\(error)") }
    try? FileHandle.standardOutput.write(contentsOf: StatusLineRelay.originalOutput(statusLineInput: input, paths: paths))
    exit(EXIT_SUCCESS)

case ClaudeIntegrationKeys.installSubcommand:
    exit(runSettingsCommand(ClaudeSettingsInstaller.install))

case ClaudeIntegrationKeys.uninstallSubcommand:
    exit(runSettingsCommand { paths, _ in
        try ClaudeSettingsInstaller.uninstall(paths: paths).forEach { warn($0.description) }
    })

default:
    warn(usage)
    exit(EX_USAGE)
}
