import Foundation
import Testing
@testable import DashboardCore

/// The data dir the request socket lives in: owner-only (`0700`) before the listener binds, whoever created it.
/// Only that directory changes; what is inside keeps its mode.
@Suite struct RequestSocketDirectoryTests {
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("socket-dir-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    private func cleanUp() { try? FileManager.default.removeItem(at: root) }

    private func mode(of url: URL) throws -> mode_t {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return info.st_mode & 0o777
    }

    @Test func createsMissingDirectoryOwnerOnly() throws {
        defer { cleanUp() }
        let directory = root.appendingPathComponent("missing/parent/data", isDirectory: true)

        try RequestSocketDirectory.makeOwnerOnly(directory)

        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory))
        #expect(isDirectory.boolValue)
        #expect(try mode(of: directory) == 0o700)
    }

    @Test func tightensAnOpenDirectoryButNothingInside() throws {
        defer { cleanUp() }
        let directory = root.appendingPathComponent("data", isDirectory: true)
        let child = directory.appendingPathComponent("child", isDirectory: true)
        let file = directory.appendingPathComponent("hook-events.jsonl")
        try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
        try Data().write(to: file)
        #expect(chmod(directory.path, 0o755) == 0)
        #expect(chmod(child.path, 0o755) == 0)
        #expect(chmod(file.path, 0o644) == 0)

        try RequestSocketDirectory.makeOwnerOnly(directory)

        #expect(try mode(of: directory) == 0o700)
        #expect(try mode(of: child) == 0o755)
        #expect(try mode(of: file) == 0o644)
    }

    @Test func keepsAnOwnerOnlyDirectory() throws {
        defer { cleanUp() }
        let directory = root.appendingPathComponent("data", isDirectory: true)
        #expect(mkdir(directory.path, 0o700) == 0)

        try RequestSocketDirectory.makeOwnerOnly(directory)
        try RequestSocketDirectory.makeOwnerOnly(directory)

        #expect(try mode(of: directory) == 0o700)
    }

    @Test func refusesAPathThatIsNotADirectory() throws {
        defer { cleanUp() }
        let file = root.appendingPathComponent("data")
        try Data().write(to: file)
        #expect(chmod(file.path, 0o644) == 0)

        #expect(throws: RequestTextSocketError.system(operation: SocketOperation.stat, code: ENOTDIR)) {
            try RequestSocketDirectory.makeOwnerOnly(file)
        }
        #expect(try mode(of: file) == 0o644)
    }
}
