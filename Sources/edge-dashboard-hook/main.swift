import DashboardCore
import Foundation

// Called by Claude Code hooks and status line. `hook` and `statusline` always exit 0 and never
// write anything but the relayed status line to stdout: a broken dashboard must not break Claude Code.

signal(SIGPIPE, SIG_IGN)

let paths = SourcePaths.resolved()
let arguments = Array(CommandLine.arguments.dropFirst())
let usage = "usage: edge-dashboard-hook hook <Event> | statusline | install | uninstall"

func readStandardInput() -> Data {
    (try? FileHandle.standardInput.readToEnd()) ?? Data()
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
    let input = readStandardInput()
    if arguments.count > 1 {
        do { try HookEventRecorder.record(event: arguments[1], stdin: input, paths: paths) } catch { warn("\(error)") }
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
