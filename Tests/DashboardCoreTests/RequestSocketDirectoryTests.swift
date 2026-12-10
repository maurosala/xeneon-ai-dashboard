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

    @Test func refusesASymlinkedDirectory() throws {
        defer { cleanUp() }
        let target = root.appendingPathComponent("elsewhere", isDirectory: true)
        let link = root.appendingPathComponent("data")
        #expect(mkdir(target.path, 0o755) == 0)
        #expect(chmod(target.path, 0o755) == 0)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

        let error = #expect(throws: RequestTextSocketError.self) { try RequestSocketDirectory.makeOwnerOnly(link) }
        // `O_NOFOLLOW` refuses the link: Darwin checks `O_DIRECTORY` first and reports ENOTDIR, other kernels ELOOP.
        let refusals: [RequestTextSocketError] = [ELOOP, ENOTDIR].map { .system(operation: SocketOperation.open, code: $0) }
        #expect(error.map(refusals.contains) == true)
        #expect(try mode(of: target) == 0o755)
    }

    /// A missing parent under a read-only directory: the parents' creation fails with its own errno, not ENOENT.
    @Test func reportsTheRealErrorWhenParentsCannotBeCreated() throws {
        let locked = root.appendingPathComponent("locked", isDirectory: true)
        #expect(mkdir(locked.path, 0o500) == 0)
        defer {
            chmod(locked.path, 0o700)
            cleanUp()
        }

        #expect(throws: RequestTextSocketError.system(operation: SocketOperation.mkdir, code: EACCES)) {
            try RequestSocketDirectory.makeOwnerOnly(locked.appendingPathComponent("a/data", isDirectory: true))
        }
    }

    @Test func refusesAPathThatIsNotADirectory() throws {
        defer { cleanUp() }
        let file = root.appendingPathComponent("data")
        try Data().write(to: file)
        #expect(chmod(file.path, 0o644) == 0)

        #expect(throws: RequestTextSocketError.system(operation: SocketOperation.open, code: ENOTDIR)) {
            try RequestSocketDirectory.makeOwnerOnly(file)
        }
        #expect(try mode(of: file) == 0o644)
    }
}
