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
}
