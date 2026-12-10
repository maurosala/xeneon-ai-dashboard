import Foundation

/// Decodes the app-server's messages. Tolerant: unknown keys and new values never throw; only a wrong shape does.
enum CodexAppServerDecoder {
    private typealias Keys = CodexAppServerKeys
    private typealias Object = [String: Any]

    // MARK: Framing

    static func message(from line: Data) throws(CodexAppServerError) -> CodexAppServerMessage {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? Object else {
            throw .unsupportedFormat("not a JSON object")
        }
        let id = try identifier(object[Keys.id])
        if let method = object[Keys.method] as? String {
            let params = try raw(object[Keys.params])
            if let id { return .serverRequest(id: id, method: method, params: params) }
            return .notification(method: method, params: params)
        }
        if let id, object.keys.contains(Keys.result) {
            return .response(id: id, result: try raw(object[Keys.result]))
        }
        if let failure = object[Keys.error] as? Object {
            guard let code = int(failure[Keys.code]), let message = failure[Keys.message] as? String else {
                throw .unsupportedFormat("malformed error")
            }
            return .error(id: id, code: code, message: message)
        }
        throw .unsupportedFormat("no method, result or error")
    }

    private static func identifier(_ value: Any?) throws(CodexAppServerError) -> JSONRPCID? {
        switch value {
        case nil, is NSNull: return nil
        case let string as String: return .string(string)
        case let number as NSNumber where CFGetTypeID(number) != CFBooleanGetTypeID():
            guard number.doubleValue == Double(number.int64Value) else { throw .unsupportedFormat("fractional id") }
            return .number(number.int64Value)
        default: throw .unsupportedFormat("bad id")
        }
    }

    /// The member's JSON bytes; an absent member reads as `null`.
    private static func raw(_ value: Any?) throws(CodexAppServerError) -> Data {
        do {
            return try JSONSerialization.data(withJSONObject: value ?? NSNull(), options: .fragmentsAllowed)
        } catch {
            throw .unsupportedFormat("unreadable member")
        }
    }

    // MARK: Account

    static func account(from result: Data) throws(CodexAppServerError) -> CodexAccountState {
        let object = try root(result)
        // `"account": null` is signed out; no `account` member (or one of another type) is a shape we do not know.
        if object[Keys.account] is NSNull { return .signedOut }
        guard let account = object[Keys.account] as? Object else { throw .unsupportedFormat("no account") }
        guard let type = account[Keys.accountType] as? String else { throw .unsupportedFormat("account without type") }
        switch type {
        case Keys.chatgptType: return .chatgpt(plan: account[Keys.planType] as? String ?? Keys.unknownPlan)
        case Keys.apiKeyType: return .apiKey
        default: return .otherProvider(type)
        }
    }

    // MARK: Rate limits

    /// A `account/rateLimits/read` result or an `account/rateLimits/updated` params. The `codex` bucket of
    /// `rateLimitsByLimitId` wins; without that map, the single `rateLimits` bucket when it is Codex's (its `limitId`
    /// absent, null or `codex`). Another limit's bucket gives an empty snapshot: nothing to show for Codex.
    static func rateLimits(from data: Data) throws(CodexAppServerError) -> CodexRateLimitsSnapshot {
        let object = try root(data)
        let bucket: Object
        if let byId = object[Keys.rateLimitsByLimitId] as? Object {
            // A present map is authoritative: without a `codex` bucket there is nothing to show for Codex.
            bucket = byId[Keys.codexLimitId] as? Object ?? [:]
        } else if let single = object[Keys.rateLimits] as? Object {
            bucket = isCodexBucket(single) ? single : [:]
        } else {
            throw .unsupportedFormat("no rate limits")
        }
        return CodexRateLimitsSnapshot(
            primary: try window(bucket[Keys.primary]), secondary: try window(bucket[Keys.secondary]),
            limitReached: bucket[Keys.rateLimitReachedType] is String
        )
    }

    /// A bucket without a `limitId` (older servers) is taken as Codex's.
    private static func isCodexBucket(_ bucket: Object) -> Bool {
        switch bucket[Keys.limitId] {
        case nil, is NSNull: true
        case let limitId as String: limitId == Keys.codexLimitId
        default: false
        }
    }

    private static func window(_ value: Any?) throws(CodexAppServerError) -> CodexRateLimitWindow? {
        guard let object = value as? Object else { return nil }
        guard let used = (object[Keys.usedPercent] as? NSNumber)?.doubleValue, used.isFinite else {
            throw .unsupportedFormat("window without usedPercent")
        }
        guard used >= 0 else { throw .unsupportedFormat("negative usedPercent") }
        guard used <= Keys.maxPlausiblePercent else { throw .unsupportedFormat("usedPercent out of range") }
        return CodexRateLimitWindow(
            usedPercent: Int(used.rounded()),
            windowMinutes: int(object[Keys.windowDurationMins]),
            resetsAt: (object[Keys.resetsAt] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        )
    }

    // MARK: Threads

    /// A `thread/read` result's `thread.name`: a string, else `nil` (null, absent or another type). Nothing else of
    /// the thread is read. No `thread` object is a shape we do not know.
    static func threadName(from result: Data) throws(CodexAppServerError) -> String? {
        guard let thread = try root(result)[Keys.thread] as? Object else { throw .unsupportedFormat("no thread") }
        return thread[Keys.threadName] as? String
    }

    /// A `thread/name/updated` notification: the thread id and its new name (`nil` when null).
    static func threadNameUpdate(from params: Data) throws(CodexAppServerError) -> CodexThreadName {
        let object = try root(params)
        guard let threadId = object[Keys.threadId] as? String else { throw .unsupportedFormat("no threadId") }
        return CodexThreadName(threadId: threadId, name: object[Keys.updatedThreadName] as? String)
    }

    // MARK: Helpers

    private static func root(_ data: Data) throws(CodexAppServerError) -> Object {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? Object else {
            throw .unsupportedFormat("not a JSON object")
        }
        return object
    }

    private static func int(_ value: Any?) -> Int? {
        (value as? NSNumber).map(\.intValue)
    }
}
