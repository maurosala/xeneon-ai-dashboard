import DashboardCore
import Foundation

// Called by Claude Code, Codex and Antigravity hooks and by Claude's status line. `hook` and `statusline` always exit 0 and
// never write anything to stdout but the relayed status line or the hook response: a broken dashboard must not
// break the agent. `hook` ends by `AppConstants.hookRelayDeadline` whatever happens. Nothing written to stderr ever
// includes stdin or request text. `install` / `uninstall` and `setup` / `teardown` are run by hand or by the install
// scripts. `quota` prints the remaining quota for agents and scripts (`QuotaCommand`).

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

/// One `hook` call:
/// 1. the deadline is armed;
/// 2. stdin is read;
/// 3. the response goes out, before recording: whatever the stdin or the data dir, Antigravity always gets its
///    answer (`PreToolUse` is never blocked), and Codex its `{}`; Claude gets nothing (the relay never decides);
/// 4. `now` is taken once;
/// 5. the line is recorded with that `now`;
/// 6. for Claude, the request text (stamped with the same `now`) goes to the app's socket; no app, no text.
func relayHook(_ invocation: HookInvocation) {
    let response = HookRelayResponse(body: invocation.responseBody)
    let deadline = HookRelayDeadline.arm(response: response)
    let input = readHookInput()
    response.writeOnce()
    let now = Date()
    do {
        try HookEventRecorder.record(provider: invocation.provider, event: invocation.event, stdin: input, paths: paths, now: now)
    } catch { warn("\(error)") }
    if invocation.provider == .claude,
       let text = ClaudeRequestExtractor.request(event: invocation.event, stdin: input, now: now) {
        RequestTextSender.send(text, to: paths.requestSocket)
    }
    deadline.cancel()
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
        warn(SetupCopy.binaryUnknown)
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

/// `setup` / `teardown`: bad arguments print the usage and exit `EX_USAGE`.
func runSetupCommand(teardown isTeardown: Bool) -> Int32 {
    let installers: [any AgentIntegrationInstaller] = [
        ClaudeIntegrationInstaller(paths: paths), CodexHooksInstaller(paths: paths), AntigravityHooksInstaller(paths: paths),
    ]
    guard let options = SetupCommand.Options.parse(Array(arguments.dropFirst()), targets: installers.map(\.target)) else {
        warn(SetupCopy.usage)
        return EX_USAGE
    }
    let action: SetupCommand.Action
    if isTeardown {
        action = .teardown
    } else {
        guard let binary = hookBinaryPath() else {
            warn(SetupCopy.binaryUnknown)
            return EX_SOFTWARE
        }
        let previewPath = ProcessInfo.processInfo.environment[SetupCopy.previewHookPathKey]
        if options.isDryRun, let previewPath, !previewPath.isEmpty {
            action = .setup(hookBinary: URL(fileURLWithPath: previewPath).resolvingSymlinksInPath().path)
        } else {
            action = .setup(hookBinary: binary)
        }
    }
    return SetupCommand(action: action, options: options, installers: installers).run()
}

switch arguments.first {
case ClaudeIntegrationKeys.hookSubcommand:
    if let invocation = HookInvocation.parse(arguments) {
        relayHook(invocation)
    } else {
        warn(usage)
        try? FileHandle.standardOutput.write(contentsOf: HookInvocation.fallbackResponseBody(for: arguments))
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

case SetupCopy.setupSubcommand:
    exit(runSetupCommand(teardown: false))

case SetupCopy.teardownSubcommand:
    exit(runSetupCommand(teardown: true))

case QuotaCommandCopy.subcommand:
    let result = QuotaCommand.run(
        arguments: Array(arguments.dropFirst()), databaseURL: paths.database, now: Date(), timeZone: .current
    )
    try? FileHandle.standardOutput.write(contentsOf: result.stdout)
    if !result.stderr.isEmpty { try? FileHandle.standardError.write(contentsOf: Data(result.stderr.utf8)) }
    exit(result.exitCode)

default:
    warn(usage)
    exit(EX_USAGE)
}
