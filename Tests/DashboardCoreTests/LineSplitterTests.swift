import Foundation
import Testing
@testable import DashboardCore

struct LineSplitterTests {
    private func lines(_ results: [Result<Data, CodexAppServerError>]) -> [String] {
        results.compactMap { try? $0.get() }.map { String(decoding: $0, as: UTF8.self) }
    }

    private func failures(_ results: [Result<Data, CodexAppServerError>]) -> [CodexAppServerError] {
        results.compactMap { result in
            if case .failure(let error) = result { return error }
            return nil
        }
    }

    @Test func splitsChunksAcrossBoundaries() {
        var splitter = LineSplitter(limit: 1024)

        let first = splitter.append(Data(#"{"a":"#.utf8))
        let second = splitter.append(Data("1}\n{\"b\":2}\n".utf8))

        #expect(first.isEmpty)
        #expect(lines(second) == [#"{"a":1}"#, #"{"b":2}"#])
    }

    @Test func partialTailIsKeptUntilItsNewline() {
        var splitter = LineSplitter(limit: 1024)

        #expect(lines(splitter.append(Data("one\ntw".utf8))) == ["one"])
        #expect(lines(splitter.append(Data("o\n".utf8))) == ["two"])
    }

    @Test func oversizedLineFailsOnceAndRecovers() {
        var splitter = LineSplitter(limit: 4)

        // The line passes the limit before its newline arrives, then goes on over several chunks.
        let start = splitter.append(Data("abcdef".utf8))
        let middle = splitter.append(Data("ghij".utf8))
        let end = splitter.append(Data("kl\nok\n".utf8))

        #expect(failures(start) == [.lineTooLong])
        #expect(middle.isEmpty)
        #expect(failures(end).isEmpty)
        #expect(lines(end) == ["ok"])
    }

    @Test func oversizedLineInOneChunkFailsOnce() {
        var splitter = LineSplitter(limit: 4)

        let results = splitter.append(Data("abcdefgh\nfine\n".utf8))

        #expect(failures(results) == [.lineTooLong])
        #expect(lines(results) == ["fine"])
    }

    @Test func lineExactlyAtTheLimitPasses() {
        var splitter = LineSplitter(limit: 4)

        #expect(lines(splitter.append(Data("abcd\n".utf8))) == ["abcd"])
    }

    @Test func emptyLinesAreSkipped() {
        var splitter = LineSplitter(limit: 1024)

        let results = splitter.append(Data("\n\na\n\nb\n".utf8))

        #expect(results.count == 2)
        #expect(lines(results) == ["a", "b"])
    }
}
