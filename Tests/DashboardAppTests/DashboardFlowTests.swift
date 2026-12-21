import Foundation
import SwiftUI
import Testing
import DashboardCore
@testable import XeneonAIDashboard

@MainActor
struct DashboardFlowTests {
    @Test func sessionBorderUsesProviderAcrossStatesAndSelections() throws {
        let now = Date.now
        for provider in Provider.allCases {
            for state in [SessionState.working(since: now), .ready(since: now)] {
                let session = SessionSnapshot(provider: provider, sessionId: "test", project: "demo",
                                              state: state, lastAction: nil)
                for (pinned, followed) in [(false, false), (true, false), (false, true)] {
                    let row = SessionLine(session: session, now: now, isPinned: pinned, isFollowed: followed,
                                          titleMaxWidth: 200, scale: 1)
                        .frame(width: 600).environment(\.isSnapshot, true)
                    let renderer = ImageRenderer(content: row)
                    renderer.scale = 2
                    let image = try #require(renderer.cgImage)
                    let bitmap = NSBitmapImageRep(cgImage: image)
                    let edge = try #require(bitmap.colorAt(x: image.width / 2, y: 0)?.usingColorSpace(.sRGB))
                    switch provider {
                    case .claude: #expect(edge.redComponent > edge.greenComponent && edge.greenComponent > edge.blueComponent)
                    case .codex: #expect(edge.blueComponent > edge.redComponent && edge.redComponent > edge.greenComponent)
                    case .antigravity: #expect(edge.blueComponent > edge.greenComponent && edge.greenComponent > edge.redComponent)
                    }
                }
            }
        }
    }

    @Test func timeSelectionKeepsToolbarWidth() {
        for compact in [false, true] {
            let widths = [15, 30, 60, 120].map { minutes in
                let controls = TopBarControls(actions: .inert, isCompact: compact,
                                              inactiveMinutes: .constant(minutes), room: true)
                return NSHostingView(rootView: controls).fittingSize.width
            }
            #expect(widths.allSatisfy { $0 > 0 && $0 == widths[0] })
        }
    }

    @Test func statisticsAreDisabledOnlyInRoom() {
        let controller = AppController()
        var view = dashboard(controller)
        var requests = 0
        view.actions.showStatistics = { requests += 1 }
        view.room = .constant(true)
        for mode in [LayoutMode.wide, .medium, .narrow] {
            view.consoleZones(mode: mode).actions.showStatistics()
        }
        #expect(requests == 0)
        view.room = .constant(false)
        view.consoleZones(mode: .wide).actions.showStatistics()
        #expect(requests == 1)
    }

    @Test func watchedHookUpdatesTheConsoleAndMostUrgentControl() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = SourcePaths(claudeProjects: root.appendingPathComponent("claude"),
                                codexSessions: root.appendingPathComponent("codex"), dataDir: root)
        let controller = AppController()
        let model = controller.viewModel
        model.start(paths: paths, anthropicAPIEnabled: false)
        defer { model.stop() }
        try await waitFor { !model.isImporting }

        let watcher = FileWatcher(roots: [root], filter: SourceChangeFilter(paths: paths), debounce: 0.02) {
            model.requestRefresh($0)
        }
        watcher.start()
        defer { watcher.stop() }

        try HookEventRecorder.record(provider: .codex, event: "UserPromptSubmit",
                                     stdin: Data(#"{"session_id":"working","cwd":"/project/one"}"#.utf8), paths: paths)
        try await waitFor { model.visibleState.workingCount == 1 }
        controller.consoleActions.pin("codex:working")
        #expect(model.detailMode == .pinned(sessionID: "codex:working"))

        try HookEventRecorder.record(event: "PermissionRequest",
                                     stdin: Data(#"{"session_id":"waiting","cwd":"/project/two","tool_name":"Bash"}"#.utf8),
                                     paths: paths)
        try await waitFor { model.visibleState.waitingCount == 1 }
        let manual = dashboard(controller)
        let zones = manual.consoleZones(mode: .wide)
        #expect(zones.unseen == ["claude:waiting"])
        #expect(zones.pinnedID == "codex:working")
        zones.actions.showMostUrgent()

        let automatic = dashboard(controller)
        #expect(automatic.consoleZones(mode: .wide).followedID == "claude:waiting")
        #expect(automatic.consoleZones(mode: .wide).unseen.isEmpty)
        #expect(model.latestHookEvents.keys.contains(.claude))

        for size in [CGSize(width: 1280, height: 360), CGSize(width: 1440, height: 900),
                     CGSize(width: 600, height: 900)] {
            let renderer = ImageRenderer(content: automatic.frame(width: size.width, height: size.height))
            let image = try #require(renderer.cgImage)
            #expect(image.width == Int(size.width))
            #expect(image.height == Int(size.height))
        }
    }

    private func dashboard(_ controller: AppController) -> DashboardView {
        let model = controller.viewModel
        return DashboardView(state: model.visibleState, preferences: .init(), now: model.now,
                             macName: "Test Mac", actions: controller.consoleActions, detail: model.detail,
                             detailMode: model.detailMode, attention: model.attention)
    }
}

/// Waits for an observable result of FSEvents or a poll scheduled on the main actor.
@MainActor
func waitFor(_ condition: () async -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(5)
    while !(await condition()) {
        try #require(clock.now < deadline, "Expected application state was not reached")
        try await Task.sleep(for: .milliseconds(10))
    }
}
