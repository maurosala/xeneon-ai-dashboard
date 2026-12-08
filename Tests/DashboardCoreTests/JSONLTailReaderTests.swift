import Foundation
import Testing
@testable import DashboardCore

struct JSONLTailReaderTests {
    private func makeTempFile(_ content: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tail-reader-\(UUID().uuidString).jsonl")
        try Data(content.utf8).write(to: url)
        return url
    }

    private func append(_ content: String, to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(content.utf8))
    }

    @Test func returnsCompleteLinesAndOffset() throws {
        let url = try makeTempFile("{\"a\":1}\n{\"b\":2}\n")
        defer { try? FileManager.default.removeItem(at: url) }
        let result = try JSONLTailReader.readNewLines(at: url, from: 0)
        #expect(result.lines == ["{\"a\":1}", "{\"b\":2}"])
        #expect(result.newOffset == 16)
        let again = try JSONLTailReader.readNewLines(at: url, from: result.newOffset)
        #expect(again.lines.isEmpty)
        #expect(again.newOffset == 16)
    }

    @Test func partialLastLineIsDeferredThenRead() throws {
        let url = try makeTempFile("a\nb")
        defer { try? FileManager.default.removeItem(at: url) }
        let first = try JSONLTailReader.readNewLines(at: url, from: 0)
        #expect(first.lines == ["a"])
        #expect(first.newOffset == 2)
        try append("c\n", to: url)
        let second = try JSONLTailReader.readNewLines(at: url, from: first.newOffset)
        #expect(second.lines == ["bc"])
        #expect(second.newOffset == 5)
    }

    @Test func truncatedFileRestartsFromZero() throws {
        let url = try makeTempFile("one\ntwo\nthree\n")
        defer { try? FileManager.default.removeItem(at: url) }
        let first = try JSONLTailReader.readNewLines(at: url, from: 0)
        try Data("x\n".utf8).write(to: url)
        let second = try JSONLTailReader.readNewLines(at: url, from: first.newOffset)
        #expect(second.lines == ["x"])
        #expect(second.newOffset == 2)
    }

    @Test func skipsEmptyLinesButAdvancesPastThem() throws {
        let url = try makeTempFile("a\n\n\nb\n")
        defer { try? FileManager.default.removeItem(at: url) }
        let result = try JSONLTailReader.readNewLines(at: url, from: 0)
        #expect(result.lines == ["a", "b"])
        #expect(result.newOffset == 6)
    }

    @Test func multibyteCharactersAreKeptIntact() throws {
        let url = try makeTempFile("caffè ☕\n")
        defer { try? FileManager.default.removeItem(at: url) }
        let result = try JSONLTailReader.readNewLines(at: url, from: 0)
        #expect(result.lines == ["caffè ☕"])
        #expect(result.newOffset == UInt64("caffè ☕\n".utf8.count))
    }

    @Test func invalidUTF8IsDecodedLossily() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tail-reader-\(UUID().uuidString).jsonl")
        try Data([0x61, 0xFF, 0x62, 0x0A]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let result = try JSONLTailReader.readNewLines(at: url, from: 0)
        #expect(result.lines == ["a\u{FFFD}b"])
        #expect(result.newOffset == 4)
    }

    @Test func boundedReadStopsAtLastCompleteLineWithinLimit() throws {
        let url = try makeTempFile("aaaa\nbbbb\ncccc\n")
        defer { try? FileManager.default.removeItem(at: url) }
        let first = try JSONLTailReader.readNewLines(at: url, from: 0, maxBytes: 7)
        #expect(first.lines == ["aaaa"])
        #expect(first.newOffset == 5)
        let second = try JSONLTailReader.readNewLines(at: url, from: first.newOffset, maxBytes: 7)
        #expect(second.lines == ["bbbb"])
        #expect(second.newOffset == 10)
    }

    @Test func boundedReadExtendsForLineLongerThanLimit() throws {
        let url = try makeTempFile("abcdefgh\nx\n")
        defer { try? FileManager.default.removeItem(at: url) }
        let result = try JSONLTailReader.readNewLines(at: url, from: 0, maxBytes: 3)
        #expect(result.lines == ["abcdefgh"])
        #expect(result.newOffset == 9)
    }

    @Test func firstLineIsReadAcrossChunks() throws {
        let long = String(repeating: "x", count: 200_000)
        let url = try makeTempFile("\(long)\nsecond\n")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try JSONLTailReader.readFirstLine(at: url) == long)
    }

    @Test func firstLineWithoutNewlineIsNil() throws {
        let url = try makeTempFile("partial")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try JSONLTailReader.readFirstLine(at: url) == nil)
    }

    @Test func missingFileThrows() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("does-not-exist-\(UUID().uuidString).jsonl")
        #expect(throws: (any Error).self) {
            try JSONLTailReader.readNewLines(at: url, from: 0)
        }
    }
}
