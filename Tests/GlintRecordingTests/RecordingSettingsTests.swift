import CoreGraphics
import Testing
@testable import GlintRecording

struct RecordingSettingsTests {
    /// A secondary display to the right of a 1000-point-tall primary, sitting 100 points up.
    private let display = CGRect(x: 1440, y: 100, width: 1200, height: 800)

    @Test func sourceRectIsDisplayLocalFromTheTopLeft() {
        let area = CGRect(x: 1540, y: 600, width: 300, height: 200)
        #expect(RecordingSettings.sourceRect(for: area, in: display) == CGRect(x: 100, y: 100, width: 300, height: 200))
    }

    @Test func sourceRectClipsToTheDisplay() {
        let area = CGRect(x: 1400, y: 850, width: 200, height: 100)
        #expect(RecordingSettings.sourceRect(for: area, in: display) == CGRect(x: 0, y: 0, width: 160, height: 50))
    }

    @Test func wholeDisplayMapsToItsOwnBounds() {
        #expect(RecordingSettings.sourceRect(for: display, in: display) == CGRect(x: 0, y: 0, width: 1200, height: 800))
    }

    @Test func pixelSizeIsScaledAndEven() {
        let settings = RecordingSettings(
            area: CGRect(x: 1440, y: 100, width: 300.75, height: 201), displayFrame: display, displayID: 1, scale: 2, frameRate: 60
        )
        #expect(settings.pixelWidth == 602)
        #expect(settings.pixelHeight == 402)
    }

    @Test func oddPixelCountsRoundToEven() {
        #expect(RecordingSettings.evenPixels(101) == 102)
        #expect(RecordingSettings.evenPixels(99.4) == 100)
        #expect(RecordingSettings.evenPixels(100) == 100)
        #expect(RecordingSettings.evenPixels(0.4) == 2)
    }
}

struct GIFExporterTests {
    @Test func capsWidthAndKeepsAspect() {
        #expect(GIFExporter.frameSize(for: CGSize(width: 2000, height: 1001)) == CGSize(width: 1000, height: 501))
        #expect(GIFExporter.frameSize(for: CGSize(width: 640, height: 360)) == CGSize(width: 640, height: 360))
    }

    @Test func samplesAtFifteenFramesPerSecond() {
        let times = GIFExporter.frameTimes(duration: 2)
        #expect(times.count == 30)
        #expect(times.last?.seconds ?? 0 < 2)
        #expect(GIFExporter.frameTimes(duration: 0.01).count == 1)
    }
}

struct ControlBarPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let size = CGSize(width: 200, height: 60)

    @Test func sitsCenteredBelowTheArea() {
        let frame = ControlBar.frame(size: size, below: CGRect(x: 300, y: 300, width: 400, height: 200), within: screen, gap: 4)
        #expect(frame == CGRect(x: 400, y: 236, width: 200, height: 60))
    }

    @Test func tucksInsideWhenThereIsNoRoomBelow() {
        let frame = ControlBar.frame(size: size, below: screen, within: screen, gap: 4)
        #expect(frame == CGRect(x: 400, y: 4, width: 200, height: 60))
    }

    @Test func staysOnScreenHorizontally() {
        let frame = ControlBar.frame(size: size, below: CGRect(x: 900, y: 300, width: 40, height: 40), within: screen, gap: 4)
        #expect(frame.maxX == screen.maxX)
    }
}

struct ElapsedTextTests {
    @Test func formatsMinutesAndHours() {
        #expect(RecordingStatusItem.elapsedText(0) == "00:00")
        #expect(RecordingStatusItem.elapsedText(83) == "01:23")
        #expect(RecordingStatusItem.elapsedText(3723) == "1:02:03")
    }
}
