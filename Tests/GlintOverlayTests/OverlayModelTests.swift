import CoreGraphics
import GlintCore
import Testing
@testable import GlintOverlay

struct OverlayModelTests {
    /// Two side-by-side displays.
    private let displays = [CGRect(x: 0, y: 0, width: 1000, height: 600), CGRect(x: 1000, y: 0, width: 800, height: 500)]
    private let windows = [
        WindowTarget(id: 1, frame: CGRect(x: 100, y: 100, width: 300, height: 200), appName: "Front", title: ""),
        WindowTarget(id: 2, frame: CGRect(x: 50, y: 50, width: 600, height: 400), appName: "Back", title: ""),
    ]

    private func model(_ mode: SelectionMode, initialArea: CGRect? = nil) -> OverlayModel {
        OverlayModel(mode: mode, displays: displays, windows: windows, initialArea: initialArea, pointer: CGPoint(x: 500, y: 300))
    }

    @Test func dragReturnsTheAreaOnItsDisplay() {
        var model = model(.area)
        #expect(model.press(at: CGPoint(x: 1100, y: 100), clickCount: 1) == nil)
        model.drag(to: CGPoint(x: 1200, y: 200))
        #expect(model.release(at: CGPoint(x: 1300, y: 250)) == .area(CGRect(x: 1100, y: 100, width: 200, height: 150), display: 1))
    }

    @Test func selectionStaysOnTheDisplayWhereTheDragBegan() {
        var model = model(.area)
        _ = model.press(at: CGPoint(x: 900, y: 100), clickCount: 1)
        #expect(model.release(at: CGPoint(x: 1300, y: 200)) == .area(CGRect(x: 900, y: 100, width: 100, height: 100), display: 0))
    }

    @Test func shortDragIsAClickAndIgnoredInAreaAndTextMode() {
        for mode in [SelectionMode.area, .text] {
            var model = model(mode)
            _ = model.press(at: CGPoint(x: 100, y: 100), clickCount: 1)
            #expect(model.release(at: CGPoint(x: 102, y: 102)) == nil)
            #expect(model.displayed == nil)
        }
    }

    @Test func recordingClickTakesTheWholeDisplay() {
        var model = model(.recording)
        model.move(to: CGPoint(x: 1400, y: 300))
        #expect(model.displayed == OverlayModel.Area(rect: displays[1], display: 1))
        _ = model.press(at: CGPoint(x: 1400, y: 300), clickCount: 1)
        #expect(model.release(at: CGPoint(x: 1401, y: 300)) == .area(displays[1], display: 1))
    }

    @Test func recordingIgnoresSpaceAndNeverPicksWindows() {
        var model = model(.recording)
        model.space(down: true)
        #expect(!model.picksWindows)
        #expect(model.hoveredWindow == nil)
    }

    @Test func windowModePicksTheTopmostWindowAndIgnoresEmptyClicks() {
        var model = model(.window)
        model.move(to: CGPoint(x: 200, y: 200))
        #expect(model.hoveredWindow?.id == 1)
        _ = model.press(at: CGPoint(x: 900, y: 550), clickCount: 1)
        #expect(model.release(at: CGPoint(x: 900, y: 550)) == nil)
        _ = model.press(at: CGPoint(x: 600, y: 400), clickCount: 1)
        #expect(model.release(at: CGPoint(x: 600, y: 400)) == .window(windows[1]))
    }

    @Test func spaceSwitchesBetweenAreaAndWindow() {
        var model = model(.area)
        model.space(down: true)
        model.space(down: false)
        #expect(model.picksWindows)
        model.space(down: true)
        #expect(!model.picksWindows)
    }

    @Test func holdingSpaceWhileDrawingMovesTheSelection() {
        var model = model(.area)
        _ = model.press(at: CGPoint(x: 100, y: 100), clickCount: 1)
        model.drag(to: CGPoint(x: 200, y: 150))
        model.space(down: true)
        model.drag(to: CGPoint(x: 260, y: 170))
        #expect(model.displayed?.rect == CGRect(x: 160, y: 120, width: 100, height: 50))
        #expect(!model.picksWindows)
        model.space(down: false)
        model.drag(to: CGPoint(x: 300, y: 200))
        #expect(model.release(at: CGPoint(x: 300, y: 200)) == .area(CGRect(x: 160, y: 120, width: 140, height: 80), display: 0))
    }

    @Test func modifiersReshapeTheRectBeingDrawn() {
        var model = model(.area)
        _ = model.press(at: CGPoint(x: 500, y: 300), clickCount: 1)
        model.drag(to: CGPoint(x: 600, y: 320))
        model.setModifiers(square: true, fromCenter: false)
        #expect(model.displayed?.rect == CGRect(x: 500, y: 300, width: 100, height: 100))
        model.setModifiers(square: false, fromCenter: true)
        #expect(model.displayed?.rect == CGRect(x: 400, y: 280, width: 200, height: 40))
    }

    @Test func adjustableSelectionMovesResizesAndWaitsForReturn() {
        var model = model(.area, initialArea: CGRect(x: 100, y: 100, width: 200, height: 100))
        #expect(model.adjustable && model.showsHandles)

        _ = model.press(at: CGPoint(x: 200, y: 150), clickCount: 1)
        #expect(model.release(at: CGPoint(x: 250, y: 170)) == nil)
        #expect(model.area?.rect == CGRect(x: 150, y: 120, width: 200, height: 100))

        _ = model.press(at: CGPoint(x: 350, y: 170), clickCount: 1)
        #expect(model.release(at: CGPoint(x: 400, y: 170)) == nil)
        #expect(model.area?.rect == CGRect(x: 150, y: 120, width: 250, height: 100))

        #expect(model.confirm() == .area(CGRect(x: 150, y: 120, width: 250, height: 100), display: 0))
    }

    @Test func adjustableDragOutsideStartsAFreshHeldSelection() {
        var model = model(.area, initialArea: CGRect(x: 100, y: 100, width: 200, height: 100))
        _ = model.press(at: CGPoint(x: 600, y: 400), clickCount: 1)
        #expect(model.release(at: CGPoint(x: 700, y: 500)) == nil)
        #expect(model.area?.rect == CGRect(x: 600, y: 400, width: 100, height: 100))
        #expect(model.press(at: CGPoint(x: 650, y: 450), clickCount: 2) == .area(CGRect(x: 600, y: 400, width: 100, height: 100), display: 0))
    }

    @Test func initialAreaIsTrimmedToItsDisplay() {
        let model = model(.area, initialArea: CGRect(x: 800, y: 400, width: 400, height: 400))
        #expect(model.area == OverlayModel.Area(rect: CGRect(x: 800, y: 400, width: 200, height: 200), display: 0))
    }
}
