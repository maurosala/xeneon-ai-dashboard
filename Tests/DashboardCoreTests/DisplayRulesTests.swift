import Testing
@testable import DashboardCore

@Suite struct DisplayRulesTests {
    @Test func edgeIsRecognizedByName() {
        #expect(DisplayRules.isEdge(name: "XENEON EDGE", pixelWidth: 1920, pixelHeight: 1080))
        #expect(DisplayRules.isEdge(name: "Corsair Xeneon Edge (2)", pixelWidth: 1920, pixelHeight: 1080))
    }

    @Test func edgeIsRecognizedByPixelSize() {
        #expect(DisplayRules.isEdge(name: "Unknown Display", pixelWidth: 2560, pixelHeight: 720))
    }

    @Test func otherScreensAreNotTheEdge() {
        #expect(!DisplayRules.isEdge(name: "Built-in Retina Display", pixelWidth: 2560, pixelHeight: 1600))
        #expect(!DisplayRules.isEdge(name: "Odyssey G9", pixelWidth: 5120, pixelHeight: 1440))
        #expect(!DisplayRules.isEdge(name: "XENEON", pixelWidth: 3440, pixelHeight: 1440))
    }

    @Test func edgeConnectedWithoutPreferenceStartsOnEdge() {
        #expect(DisplayRules.initialWindowMode(saved: nil, isEdgeConnected: true) == .edge)
        #expect(DisplayRules.initialWindowMode(saved: .edge, isEdgeConnected: true) == .edge)
    }

    @Test func missingEdgeStartsAsWindow() {
        #expect(DisplayRules.initialWindowMode(saved: nil, isEdgeConnected: false) == .window)
        #expect(DisplayRules.initialWindowMode(saved: .edge, isEdgeConnected: false) == .window)
    }

    @Test func savedWindowPreferenceWins() {
        #expect(DisplayRules.initialWindowMode(saved: .window, isEdgeConnected: true) == .window)
        #expect(DisplayRules.initialWindowMode(saved: .window, isEdgeConnected: false) == .window)
    }

    @Test func savedFloatingPreferenceWinsWithOrWithoutTheEdge() {
        #expect(DisplayRules.initialWindowMode(saved: .floating, isEdgeConnected: true) == .floating)
        #expect(DisplayRules.initialWindowMode(saved: .floating, isEdgeConnected: false) == .floating)
        let placement = DisplayRules.initialPlacement(saved: .floating, isEdgeConnected: false)
        #expect(placement == WindowPlacement(mode: .floating))
        #expect(DisplayRules.placementAfterScreenChange(placement, isEdgeConnected: true, timeSinceLaunch: 0) == placement)
    }

    @Test func edgeDisappearingFallsBackToWindowAndComesBack() {
        let onEdge = WindowPlacement(mode: .edge)
        let displaced = DisplayRules.placementAfterScreenChange(onEdge, isEdgeConnected: false)
        #expect(displaced == WindowPlacement(mode: .window, isDisplacedFromEdge: true))
        // Another screen change while the Edge is still missing keeps the window.
        #expect(DisplayRules.placementAfterScreenChange(displaced, isEdgeConnected: false) == displaced)
        #expect(DisplayRules.placementAfterScreenChange(displaced, isEdgeConnected: true) == onEdge)
    }

    @Test func edgeStaysWhileConnected() {
        let onEdge = WindowPlacement(mode: .edge)
        #expect(DisplayRules.placementAfterScreenChange(onEdge, isEdgeConnected: true) == onEdge)
    }

    @Test func chosenWindowNeverJumpsToTheEdge() {
        let window = WindowPlacement(mode: .window)
        #expect(DisplayRules.placementAfterScreenChange(window, isEdgeConnected: true) == window)
        #expect(DisplayRules.placementAfterScreenChange(window, isEdgeConnected: false) == window)
    }

    @Test func edgeAppearingWithinTheLaunchGraceGetsTheWindow() {
        for saved in [nil, WindowMode.edge] {
            let initial = DisplayRules.initialPlacement(saved: saved, isEdgeConnected: false)
            #expect(initial == WindowPlacement(mode: .window, isAwaitingEdgeAtLaunch: true))
            #expect(DisplayRules.placementAfterScreenChange(initial, isEdgeConnected: true, timeSinceLaunch: 30) == WindowPlacement(mode: .edge))
            #expect(DisplayRules.placementAfterScreenChange(
                initial, isEdgeConnected: true, timeSinceLaunch: AppConstants.launchEdgeGracePeriod) == WindowPlacement(mode: .edge))
        }
        #expect(AppConstants.launchEdgeGracePeriod == 120)
    }

    @Test func edgeAppearingAfterTheLaunchGraceDoesNotMoveTheWindow() {
        let initial = DisplayRules.initialPlacement(saved: .edge, isEdgeConnected: false)
        let late = AppConstants.launchEdgeGracePeriod + 1
        #expect(DisplayRules.placementAfterScreenChange(initial, isEdgeConnected: true, timeSinceLaunch: late) == initial)
        // Other screen changes during the grace keep waiting.
        #expect(DisplayRules.placementAfterScreenChange(initial, isEdgeConnected: false, timeSinceLaunch: 10) == initial)
    }

    @Test func savedWindowOrConnectedEdgeDoNotWaitAtLaunch() {
        #expect(DisplayRules.initialPlacement(saved: .window, isEdgeConnected: false) == WindowPlacement(mode: .window))
        #expect(DisplayRules.initialPlacement(saved: nil, isEdgeConnected: true) == WindowPlacement(mode: .edge))
        let chosen = DisplayRules.initialPlacement(saved: .window, isEdgeConnected: false)
        #expect(DisplayRules.placementAfterScreenChange(chosen, isEdgeConnected: true, timeSinceLaunch: 1) == chosen)
    }
}

@Suite struct WindowModeRulesTests {
    @Test func fullScreenFromStandardOrFloatingOnly() {
        #expect(DisplayRules.allowsFullScreen(.window))
        #expect(DisplayRules.allowsFullScreen(.floating))
        #expect(!DisplayRules.allowsFullScreen(.edge))
    }

    /// The menu, the settings picker and the top bar share this rule: Edge needs its screen.
    @Test func edgeIsSelectableOnlyWithItsScreen() {
        #expect(DisplayRules.isSelectable(.edge, isEdgeConnected: true))
        #expect(!DisplayRules.isSelectable(.edge, isEdgeConnected: false))
        #expect(DisplayRules.isSelectable(.window, isEdgeConnected: false))
        #expect(DisplayRules.isSelectable(.floating, isEdgeConnected: false))
    }

    @Test func floatingIsSuspendedWhileFullScreen() {
        #expect(DisplayRules.floatsAboveOthers(.floating, isFullScreen: false))
        #expect(!DisplayRules.floatsAboveOthers(.floating, isFullScreen: true))
        #expect(!DisplayRules.floatsAboveOthers(.window, isFullScreen: false))
        #expect(!DisplayRules.floatsAboveOthers(.edge, isFullScreen: false))
    }
}
