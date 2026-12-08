import Foundation

/// Reads the complete lines appended to a JSONL file since a given byte offset.
/// Offsets are byte offsets; cuts happen only at `\n` (0x0A), which is never part
/// of a multi-byte UTF-8 sequence, so characters are never split.
public enum JSONLTailReader {
    private static let newline = UInt8(ascii: "\n")

    /// - Returns: non-empty complete lines and the offset of the first byte after the last `\n`.
    ///   A trailing unterminated line is left for the next call. If `offset` is past the end
    ///   of the file (truncated or recreated), reading restarts from 0.
    /// - Throws: any file-system error (e.g. missing file); the caller decides how to react.
    public static func readNewLines(at url: URL, from offset: UInt64) throws -> (lines: [String], newOffset: UInt64) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let fileSize = try handle.seekToEnd()
        let start = offset > fileSize ? 0 : offset
        try handle.seek(toOffset: start)
        let data = try handle.readToEnd() ?? Data()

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
}
