import Foundation

/// Reads the complete lines appended to a JSONL file since a given byte offset.
/// Offsets are byte offsets; cuts happen only at `\n` (0x0A), which is never part
/// of a multi-byte UTF-8 sequence, so characters are never split.
public enum JSONLTailReader {
    private static let newline = UInt8(ascii: "\n")
    private static let firstLineChunkBytes = 64 * 1024

    /// - Returns: non-empty complete lines and the offset of the first byte after the last `\n`.
    ///   A trailing unterminated line is left for the next call. If `offset` is past the end
    ///   of the file (truncated or recreated), reading restarts from 0.
    /// - Parameter maxBytes: when set, reads about this many bytes (call again for the rest); the read is
    ///   extended only as far as needed to hold one complete line. nil reads to the end of the file.
    /// - Throws: any file-system error (e.g. missing file); the caller decides how to react.
    public static func readNewLines(
        at url: URL, from offset: UInt64, maxBytes: Int? = nil
    ) throws -> (lines: [String], newOffset: UInt64) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        return try readNewLines(from: handle, offset: offset, maxBytes: maxBytes)
    }

    static func readNewLines(
        from handle: FileHandle, offset: UInt64, maxBytes: Int?
    ) throws -> (lines: [String], newOffset: UInt64) {
        let fileSize = try handle.seekToEnd()
        let start = offset > fileSize ? 0 : offset
        try handle.seek(toOffset: start)
        let data = try read(handle, maxBytes: maxBytes)

        guard let lastNewline = data.lastIndex(of: newline) else {
            return ([], start)
        }
        let complete = data[data.startIndex...lastNewline]
        let lines = complete
            .split(separator: newline, omittingEmptySubsequences: true)
            .map { String(decoding: $0, as: UTF8.self) }
        let consumed = UInt64(data.distance(from: data.startIndex, to: lastNewline) + 1)
        return (lines, start + consumed)
    }

    /// Up to `maxBytes`, extended chunk by chunk until the data holds a `\n` or the file ends.
    private static func read(_ handle: FileHandle, maxBytes: Int?) throws -> Data {
        guard let maxBytes else { return try handle.readToEnd() ?? Data() }
        var data = Data()
        while let chunk = try handle.read(upToCount: maxBytes), !chunk.isEmpty {
            data.append(chunk)
            if chunk.contains(newline) { break }
        }
        return data
    }

    /// The first complete line of the file, read in chunks (only as far as its `\n`); nil if there is none yet.
    /// - Throws: any file-system error (e.g. missing file).
    public static func readFirstLine(at url: URL) throws -> String? {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let data = try read(handle, maxBytes: firstLineChunkBytes)
        guard let end = data.firstIndex(of: newline) else { return nil }
        return String(decoding: data[data.startIndex..<end], as: UTF8.self)
    }
}
