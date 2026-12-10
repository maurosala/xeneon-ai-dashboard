import Foundation
import Testing
@testable import DashboardCore

struct FontDirectoryLocatorTests {
    private let executable = URL(fileURLWithPath: "/r/.build/arm64/debug/XeneonAIDashboard")

    @Test func candidatesPreferBundleThenRepo() {
        let bundle = URL(fileURLWithPath: "/A.app/Contents/Resources")
        let paths = FontDirectoryLocator.candidates(bundleResources: bundle, executable: executable).map(\.path)
        #expect(paths == [
            "/A.app/Contents/Resources/Fonts",
            "/r/.build/arm64/debug/resources/fonts",
            "/r/.build/arm64/resources/fonts",
            "/r/.build/resources/fonts",
            "/r/resources/fonts",
            "/resources/fonts",
        ])
    }

    @Test func nilBundleStartsWithRepoWalk() {
        let paths = FontDirectoryLocator.candidates(bundleResources: nil, executable: executable).map(\.path)
        #expect(paths.first == "/r/.build/arm64/debug/resources/fonts")
        #expect(!paths.contains { $0.hasSuffix("/Fonts") })
    }

    @Test func walkIsBounded() {
        let deep = URL(fileURLWithPath: "/a/b/c/d/e/f/g/h/i/XeneonAIDashboard")
        let paths = FontDirectoryLocator.candidates(bundleResources: URL(fileURLWithPath: "/B"), executable: deep)
        #expect(paths.count == 7)
    }

    @Test func insideAnAppBundleOnlyTheBundleFontsAreCandidates() {
        let app = URL(fileURLWithPath: "/Users/u/Applications/A.app/Contents/MacOS/XeneonAIDashboard")
        let bundle = URL(fileURLWithPath: "/Users/u/Applications/A.app/Contents/Resources")
        #expect(FontDirectoryLocator.candidates(bundleResources: bundle, executable: app).map(\.path)
            == ["/Users/u/Applications/A.app/Contents/Resources/Fonts"])
        #expect(FontDirectoryLocator.candidates(bundleResources: nil, executable: app).isEmpty)
    }
}
