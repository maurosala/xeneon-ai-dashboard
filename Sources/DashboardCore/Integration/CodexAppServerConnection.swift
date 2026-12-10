import Foundation

/// One `codex app-server` child speaking JSON-RPC over stdio, one message per line.
///
/// - `start()` launches it and does the handshake: `initialize`, its response, then the `initialized` notification.
/// - Requests carry increasing numeric ids; a reply is matched by id, a missing one ends in `.timedOut`.
/// - Notifications go to `notifications`. Server requests are never served: each gets a -32601 error reply.
/// - An undecodable or oversized line, or an error without id, fails every pending request: the protocol is off.
/// - The child's exit fails every pending request with `.processExited` and finishes `notifications`.
/// - `close()` closes stdin, then SIGTERM and SIGKILL go to the child's process group (never to another process).
/// - No I/O blocks the actor: stdout arrives through a `readabilityHandler`, stdin is written on a serial queue,
///   stderr is drained on a `DedicatedThread` and dropped; the wait that orders the exit after stdout's end runs on
///   one too, so a full `DispatchQueue.global()` pool never delays the exit.
public actor CodexAppServerConnection {
    private typealias Keys = CodexAppServerKeys
    private typealias Reply = Result<Data, CodexAppServerError>

    /// What the child did, in order: stdout chunks, then its exit (after stdout's end, or after a grace period
    /// when a grandchild keeps stdout open).
    private enum Event: Sendable {
        case output(Data)
        case exited(Int32)
    }

    private struct PendingRequest {
        let continuation: CheckedContinuation<Reply, Never>
        let timeout: Task<Void, Never>
    }

    /// Server notifications only; finishes when the child exits or the connection closes.
    public nonisolated let notifications: AsyncStream<CodexAppServerMessage>
    private let notificationSink: AsyncStream<CodexAppServerMessage>.Continuation
    private let executable: URL
    private let arguments: [String]
    private let requestTimeout: TimeInterval
    private let stdinQueue = DispatchQueue(label: AppConstants.codexStdinQueueLabel)

    private var splitter: LineSplitter
    private var process: Process?
    private var stdin: FileHandle?
    private var stdout: FileHandle?
    private var nextID: Int64 = 1
    private var pending: [JSONRPCID: PendingRequest] = [:]
    private var exitWaiters: [Int: CheckedContinuation<Void, Never>] = [:]
    private var nextExitWaiter = 0
    private var isClosing = false
    /// Set once the child exited or the connection closed: the status reported to requests from then on.
    private var termination: Int32?

    public init(
        executable: URL,
        arguments: [String] = CodexAppServerKeys.appServerArguments,
        requestTimeout: TimeInterval = AppConstants.codexRequestTimeout,
        lineLimit: Int = AppConstants.codexLineLimit
    ) {
        self.executable = executable
        self.arguments = arguments
        self.requestTimeout = requestTimeout
        splitter = LineSplitter(limit: lineLimit)
        (notifications, notificationSink) = AsyncStream.makeStream()
    }

    public var isRunning: Bool { process != nil && termination == nil }

    /// Launches the server and completes the handshake. Any failure ends the connection (the server is closed,
    /// `notifications` finishes): a failed connection is not reused.
    public func start() async throws(CodexAppServerError) {
        if let failure = endedError { throw failure }
        guard process == nil else { return }
        do throws(CodexAppServerError) {
            try launch()
        } catch {
            finish(ProcessRunner.launchFailureStatus)
            throw error
        }
        do throws(CodexAppServerError) {
            _ = try await call(Keys.initializeMethod, params: Self.initializeParams)
        } catch {
            await close()
            throw error
        }
        send(try Self.line([Keys.method: Keys.initializedMethod, Keys.params: [String: Any]()]))
    }

    /// The `result` bytes of the reply to `method`. `params` are raw JSON bytes; `nil` sends no `params` member.
    public func request(_ method: String, params: Data?) async throws(CodexAppServerError) -> Data {
        try await call(method, params: params.map { json throws(CodexAppServerError) in try Self.object(json) })
    }

    /// `params` is a JSON value (`JSONSerialization` types).
    private func call(_ method: String, params: Any?) async throws(CodexAppServerError) -> Data {
        if let failure = endedError { throw failure }
        guard process != nil else { throw .launchFailed("not started") }
        let id = JSONRPCID.number(nextID)
        nextID += 1
        var envelope: [String: Any] = [Keys.id: Self.jsonValue(id), Keys.method: method]
        if let params { envelope[Keys.params] = params }
        let line = try Self.line(envelope)
        let reply = await withCheckedContinuation { (continuation: CheckedContinuation<Reply, Never>) in
            let timeout = Task { [requestTimeout] in
                guard (try? await Task.sleep(for: .seconds(requestTimeout))) != nil else { return }
                self.resolve(id, .failure(.timedOut))
            }
            pending[id] = PendingRequest(continuation: continuation, timeout: timeout)
            send(line)
        }
        return try reply.get()
    }

    /// Closes stdin, waits `codexShutdownGrace` for the exit, then SIGTERM to the process group and SIGKILL after
    /// `credentialReadKillGrace`. Pending requests fail with `.processExited`; `notifications` finishes, also when
    /// the server was never started.
    public func close() async {
        guard termination == nil, !isClosing else { return }
        guard let process else { return finish(ProcessRunner.launchFailureStatus) }
        isClosing = true
        let pid = process.processIdentifier
        closeStdin()
        await waitForExit(within: AppConstants.codexShutdownGrace)
        // Even after the child's exit: a grandchild may still hold the group.
        ProcessRunner.send(SIGTERM, toGroupOf: pid, process: process)
        await waitForExit(within: AppConstants.credentialReadKillGrace)
        ProcessRunner.send(SIGKILL, toGroupOf: pid, process: process)
        await waitForExit(within: AppConstants.credentialReadKillGrace)
        finish(ProcessRunner.launchFailureStatus)
    }

    /// Why no request can go out any more, if so.
    private var endedError: CodexAppServerError? {
        if let termination { return .processExited(termination) }
        if isClosing { return .processExited(ProcessRunner.launchFailureStatus) }
        return nil
    }

    // MARK: Incoming

    private func handle(_ event: Event) {
        switch event {
        case .output(let chunk):
            for line in splitter.append(chunk) { receive(line) }
        case .exited(let status):
            finish(status)
        }
    }

    private func receive(_ line: Result<Data, CodexAppServerError>) {
        let message: CodexAppServerMessage
        do throws(CodexAppServerError) {
            message = try CodexAppServerDecoder.message(from: line.get())
        } catch {
            failPending(error)
            return
        }
        switch message {
        case .response(let id, let result):
            resolve(id, .success(result))
        case .error(let id?, let code, let text):
            resolve(id, .failure(.rpc(code: code, message: text)))
        case .error(nil, let code, let text):
            failPending(.rpc(code: code, message: text))
        case .notification:
            notificationSink.yield(message)
        case .serverRequest(let id, _, _):
            let error: [String: Any] = [Keys.code: Keys.methodNotFoundCode, Keys.message: Keys.methodNotFoundMessage]
            // A dictionary of JSON values: encoding cannot fail.
            if let reply = try? Self.line([Keys.id: Self.jsonValue(id), Keys.error: error]) { send(reply) }
        }
    }

    private func resolve(_ id: JSONRPCID, _ reply: Reply) {
        guard let request = pending.removeValue(forKey: id) else { return }
        request.timeout.cancel()
        request.continuation.resume(returning: reply)
    }

    private func failPending(_ error: CodexAppServerError) {
        for id in Array(pending.keys) { resolve(id, .failure(error)) }
    }

    /// The end of the connection: once, at the child's exit, at the end of `close()` or at a launch failure.
    private func finish(_ status: Int32) {
        guard termination == nil else { return }
        termination = status
        failPending(.processExited(status))
        notificationSink.finish()
        stdout?.readabilityHandler = nil
        stdout = nil
        closeStdin()
        for waiter in exitWaiters.values { waiter.resume() }
        exitWaiters.removeAll()
    }

    /// Returns at the end of the connection, or after `seconds`.
    private func waitForExit(within seconds: TimeInterval) async {
        guard termination == nil else { return }
        let key = nextExitWaiter
        nextExitWaiter += 1
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            exitWaiters[key] = continuation
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                self.exitWaiters.removeValue(forKey: key)?.resume()
            }
        }
    }

    // MARK: Outgoing

    private func send(_ line: Data) {
        guard let stdin else { return }
        stdinQueue.async {
            // EPIPE means the server is gone: its exit fails what is pending, nothing to do here.
            try? stdin.write(contentsOf: line)
        }
    }

    /// After every queued write, so the server reads all of them before its EOF.
    private func closeStdin() {
        guard let stdin else { return }
        self.stdin = nil
        stdinQueue.async {
            // Closing a pipe end cannot fail in a way worth reporting: the server sees EOF either way.
            try? stdin.close()
        }
    }
}

// MARK: - Launch

extension CodexAppServerConnection {
    private func launch() throws(CodexAppServerError) {
        let pipes = (0..<3).compactMap { _ in ClosingOnExecPipe() }
        guard pipes.count == 3 else {
            pipes.forEach { $0.closeAll() }
            throw .launchFailed("pipe: errno \(errno)")
        }
        let (input, output, errors) = (pipes[0], pipes[1], pipes[2])
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = FileHandle(fileDescriptor: input.readEnd, closeOnDealloc: false)
        process.standardOutput = FileHandle(fileDescriptor: output.writeEnd, closeOnDealloc: false)
        process.standardError = FileHandle(fileDescriptor: errors.writeEnd, closeOnDealloc: false)

        let (events, sink) = AsyncStream.makeStream(of: Event.self)
        let outputEnded = DispatchSemaphore(value: 0)
        process.terminationHandler = { child in
            let status = child.terminationStatus
            DedicatedThread.run {
                // Lines written before the exit come first; a grandchild holding stdout delays the exit by the grace.
                _ = outputEnded.wait(timeout: .now() + AppConstants.credentialReadKillGrace)
                sink.yield(.exited(status))
                sink.finish()
            }
        }
        do {
            try process.run()
        } catch {
            pipes.forEach { $0.closeAll() }
            throw .launchFailed(ErrorText.short(error))
        }
        input.closeReadEnd()
        output.closeWriteEnd()
        errors.closeWriteEnd()

        // A write after the server's exit gives EPIPE instead of killing this process with SIGPIPE.
        _ = fcntl(input.writeEnd, F_SETNOSIGPIPE, 1)
        stdin = FileHandle(fileDescriptor: input.writeEnd, closeOnDealloc: true)
        let reader = FileHandle(fileDescriptor: output.readEnd, closeOnDealloc: true)
        reader.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                outputEnded.signal()
            } else {
                sink.yield(.output(chunk))
            }
        }
        stdout = reader
        let stderr = OutputBuffer(limit: AppConstants.codexStderrLimit)
        DedicatedThread.run { stderr.drain(errors.readEnd, chunkSize: ProcessRunner.readChunkSize) }
        self.process = process
        Task { [weak self] in
            for await event in events { await self?.handle(event) }
        }
    }

    // MARK: Encoding

    private static var initializeParams: [String: Any] {
        let clientInfo = [
            Keys.clientInfoName: Keys.clientName,
            Keys.clientInfoTitle: Keys.clientTitle,
            Keys.clientInfoVersion: Keys.clientVersion,
        ]
        return [Keys.clientInfo: clientInfo]
    }

    private static func jsonValue(_ id: JSONRPCID) -> Any {
        switch id {
        case .number(let number): NSNumber(value: number)
        case .string(let string): string
        }
    }

    private static func object(_ json: Data) throws(CodexAppServerError) -> Any {
        do {
            return try JSONSerialization.jsonObject(with: json, options: .fragmentsAllowed)
        } catch {
            throw .unsupportedFormat("params are not JSON")
        }
    }

    /// One message line. Sorted keys keep the bytes stable: a request starts with its `id`.
    private static func line(_ envelope: [String: Any]) throws(CodexAppServerError) -> Data {
        do {
            let json = try JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys, .withoutEscapingSlashes])
            return json + Data("\n".utf8)
        } catch {
            throw .unsupportedFormat("unencodable message")
        }
    }
}
