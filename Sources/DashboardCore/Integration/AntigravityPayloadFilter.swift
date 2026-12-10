import Foundation

/// Reduces an Antigravity hook stdin object to what `hook-events.jsonl` may keep (R7, R6): the kept fields of
/// `AntigravityHooksKeys`, each only with its expected JSON shape, `toolCall` reduced to `id` and `name`, plus the
/// derived `surface`. Prompts, tool arguments, paths under `~/.gemini` and errors never reach the line: a kept key
/// holding an object or an array of objects is dropped, so nothing nested can carry them either.
public enum AntigravityPayloadFilter {
    private typealias K = AntigravityHooksKeys

    public static func filtered(_ payload: [String: Any]) -> [String: Any] {
        var kept: [String: Any] = [:]
        for (key, value) in payload {
            if let value = keptValue(key: key, value: value) { kept[key] = value }
        }
        if let toolCall = payload[K.toolCall] as? [String: Any] {
            let reduced = toolCall.filter { K.toolCallKeptFields.contains($0.key) && isScalarIdentifier($0.value) }
            if !reduced.isEmpty { kept[K.toolCall] = reduced }
        }
        kept[K.surface] = AntigravitySurface(transcriptPath: payload[K.transcriptPath]).rawValue
        return kept
    }

    private static func keptValue(key: String, value: Any) -> Any? {
        if K.keptStringFields.contains(key) { return value as? String }
        if K.keptStringArrayFields.contains(key) { return (value as? [Any])?.compactMap { $0 as? String } }
        if K.keptNumberFields.contains(key) { return isNumber(value) ? value : nil }
        if K.keptBooleanFields.contains(key) { return isBoolean(value) ? value : nil }
        return nil
    }

    /// A tool-call `id` or `name`: a string or a number, never a container.
    private static func isScalarIdentifier(_ value: Any) -> Bool {
        value is String || isNumber(value)
    }

    /// JSON numbers and booleans both arrive as `NSNumber`; only `CFBoolean` is a boolean.
    private static func isBoolean(_ value: Any) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    private static func isNumber(_ value: Any) -> Bool {
        value is NSNumber && !isBoolean(value)
    }
}

extension AntigravitySurface {
    private typealias K = AntigravityHooksKeys

    /// The surface whose data dir (`~/.gemini/<dir>/…`) holds the transcript. Compares whole path components after
    /// the first `.gemini` component, so `antigravity-cli` is never read as `antigravity`; never touches the file
    /// system. A missing, non-string or foreign path is `unknown`.
    init(transcriptPath: Any?) {
        guard let path = transcriptPath as? String else {
            self = .unknown
            return
        }
        let components = path.split(separator: K.pathSeparator).map(String.init)
        guard let dataDir = components.firstIndex(of: K.dataRootComponent).map({ $0 + 1 }),
              components.indices.contains(dataDir + 1),   // something under the data dir, not the dir itself
              let surface = K.surfaceDataDirs[components[dataDir]]
        else {
            self = .unknown
            return
        }
        self = surface
    }
}
