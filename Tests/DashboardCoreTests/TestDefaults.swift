import Foundation
import Testing

/// Runs `body` with a throwaway defaults suite, then removes it. The suite name is an absolute path, so its plist
/// lives in a temporary folder: a named suite would leave an empty `<suite>.plist` in ~/Library/Preferences after
/// every run (cfprefsd writes it seconds after `removePersistentDomain`, too late to delete).
func withDefaultsSuite(_ body: (UserDefaults) -> Void) throws {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("XeneonAIDashboardTests-\(UUID())", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let name = folder.appendingPathComponent("defaults").path
    let defaults = try #require(UserDefaults(suiteName: name))
    defer {
        defaults.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: folder)
    }
    body(defaults)
}
