import Foundation

/// A small JSON state file in the data directory (saved sessions, saved agents view).
/// Loading: a missing file is a first run (`nil`, quiet); an unreadable one is logged and gives `nil`.
/// Saving is atomic (temporary file, then rename): a crash never leaves a half-written file.
enum JSONStateFile {
    static func load<Value: Decodable>(_ type: Value.Type, from url: URL, log: (String) -> Void) -> Value? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            return try JSONDecoder().decode(type, from: Data(contentsOf: url))
        } catch {
            log("\(url.lastPathComponent): ignored, starting empty: \(ErrorText.short(error))")
            return nil
        }
    }

    static func save<Value: Encodable>(_ value: Value, to url: URL, log: (String) -> Void) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
        } catch {
            log("\(url.lastPathComponent): not saved: \(ErrorText.short(error))")
        }
    }
}
