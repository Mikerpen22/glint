import AppKit
import Carbon.HIToolbox
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import GlintCore

struct ScreenSpaceTests {
    @Test func flipMirrorsAcrossThePrimaryDisplay() {
        let appKit = CGRect(x: 100, y: 50, width: 300, height: 200)
        let quartz = ScreenSpace.flip(appKit, primaryHeight: 1000)
        #expect(quartz == CGRect(x: 100, y: 750, width: 300, height: 200))
        #expect(ScreenSpace.flip(quartz, primaryHeight: 1000) == appKit)
    }
}

struct FrozenDisplayTests {
    /// A 2x display, 100×50 points, whose top half is red and bottom half is blue.
    private func display(origin: CGPoint = .zero) -> FrozenDisplay {
        let context = CGContext(
            data: nil, width: 200, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 200, height: 50))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 50, width: 200, height: 50))
        return FrozenDisplay(id: 1, frame: CGRect(origin: origin, size: CGSize(width: 100, height: 50)), image: context.makeImage()!)
    }

    private func centerColor(_ image: CGImage) -> (red: UInt8, blue: UInt8) {
        let pixel = NSBitmapImageRep(cgImage: image).colorAt(x: image.width / 2, y: image.height / 2)!
        return (UInt8(pixel.redComponent * 255), UInt8(pixel.blueComponent * 255))
    }

    @Test func cropsAtNativeResolution() throws {
        let image = try #require(display().crop(CGRect(x: 10, y: 5, width: 30, height: 10)))
        #expect(image.width == 60)
        #expect(image.height == 20)
    }

    @Test func upperPointsMapToTheTopOfTheImage() throws {
        let top = try #require(display().crop(CGRect(x: 0, y: 30, width: 100, height: 10)))
        let bottom = try #require(display().crop(CGRect(x: 0, y: 5, width: 100, height: 10)))
        #expect(centerColor(top).red == 255)
        #expect(centerColor(bottom).blue == 255)
    }

    @Test func honorsTheDisplayOriginInGlobalSpace() throws {
        let secondary = display(origin: CGPoint(x: -100, y: 200))
        let image = try #require(secondary.crop(CGRect(x: -100, y: 230, width: 100, height: 10)))
        #expect(centerColor(image).red == 255)
    }

    @Test func clipsToTheDisplayAndRejectsEmptyAreas() throws {
        let clipped = try #require(display().crop(CGRect(x: 90, y: 40, width: 50, height: 50)))
        #expect(clipped.width == 20)
        #expect(clipped.height == 20)
        #expect(display().crop(CGRect(x: 500, y: 500, width: 10, height: 10)) == nil)
        #expect(display().crop(CGRect(x: 10, y: 10, width: 0.2, height: 10)) == nil)
    }

    @Test func roundsHalfPointEdgesToWholePixels() throws {
        let image = try #require(display().crop(CGRect(x: 10.5, y: 10.5, width: 20, height: 10)))
        #expect(image.width == 40)
        #expect(image.height == 20)
    }
}

struct DemoSceneTests {
    private let frame = CGRect(x: 0, y: 0, width: 1920, height: 1080)

    @Test func backdropsCoverTheMenuBarAndABottomDock() {
        let visible = CGRect(x: 0, y: 70, width: 1920, height: 973)
        #expect(DemoScene.systemBars(frame: frame, visible: visible) == [
            CGRect(x: 0, y: 1043, width: 1920, height: 37),
            CGRect(x: 0, y: 0, width: 1920, height: 70),
        ])
    }

    @Test func backdropsCoverADockOnTheLeft() {
        let visible = CGRect(x: 64, y: 0, width: 1856, height: 1043)
        #expect(DemoScene.systemBars(frame: frame, visible: visible) == [
            CGRect(x: 0, y: 1043, width: 1920, height: 37),
            CGRect(x: 0, y: 0, width: 64, height: 1043),
        ])
    }
}

struct WindowTargetTests {
    @Test func topmostPicksTheFrontWindowUnderThePoint() {
        let front = WindowTarget(id: 1, frame: CGRect(x: 50, y: 50, width: 100, height: 100), appName: "A", title: "")
        let back = WindowTarget(id: 2, frame: CGRect(x: 0, y: 0, width: 400, height: 400), appName: "B", title: "")
        #expect([front, back].topmost(at: CGPoint(x: 60, y: 60))?.id == 1)
        #expect([front, back].topmost(at: CGPoint(x: 300, y: 300))?.id == 2)
        #expect([front, back].topmost(at: CGPoint(x: 900, y: 900)) == nil)
    }
}

struct ExporterTests {
    @Test func namesFilesLikeMacOSScreenshots() {
        let date = Calendar(identifier: .gregorian).date(from: DateComponents(
            timeZone: .current, year: 2026, month: 3, day: 7, hour: 9, minute: 5, second: 2
        ))!
        #expect(Exporter.baseName(for: date) == "Glint 2026-03-07 at 09.05.02")
    }

    @Test func picksTheFirstFreeName() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(Exporter.uniqueURL(in: folder, baseName: "Shot", fileExtension: "png").lastPathComponent == "Shot.png")
        try Data().write(to: folder.appending(path: "Shot.png"))
        try Data().write(to: folder.appending(path: "Shot 2.png"))
        #expect(Exporter.uniqueURL(in: folder, baseName: "Shot", fileExtension: "png").lastPathComponent == "Shot 3.png")
    }

    @Test func savesWithRetinaDPIAndResavesInPlaceInTheFilesFormat() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let shot = Screenshot(image: DemoScene.make(frame: CGRect(x: 0, y: 0, width: 200, height: 120), scale: 2).display.image, scale: 2)

        let saved = try await Exporter.save(shot, in: folder, format: .png)
        let url = try #require(saved.fileURL)
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyDPIWidth] as? Double == 144)
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 400)

        let resaved = try await Exporter.save(saved, in: folder, format: .jpeg)
        #expect(resaved.fileURL == url)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).count == 1)
        let resavedSource = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        #expect(CGImageSourceGetType(resavedSource) as String? == UTType.png.identifier)
    }
}

struct HotkeyTests {
    @Test func displaysModifiersInMenuOrder() {
        let combo = KeyCombo(keyCode: kVK_ANSI_4, modifiers: [.command, .shift, .option, .control])
        #expect(combo.displayString.hasPrefix("⌃⌥⇧⌘"))
        #expect(KeyCombo(keyCode: kVK_Space, modifiers: [.command]).displayString == "⌘Space")
    }

    @Test func translatesToCarbonModifiers() {
        let combo = KeyCombo(keyCode: kVK_ANSI_4, modifiers: [.command, .shift])
        #expect(combo.carbonModifiers == UInt32(cmdKey | shiftKey))
    }

    @Test func defaultsLeaveTheSystemShortcutsAlone() {
        let systemCombos = [kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5].map { KeyCombo(keyCode: $0, modifiers: [.command, .shift]) }
        let defaults = HotkeyAction.allCases.compactMap(\.defaultCombo)
        #expect(Set(defaults).isDisjoint(with: systemCombos))
        #expect(Set(defaults).count == defaults.count)
    }
}

struct PreferencesTests {
    @Test func persistsChangesAcrossInstances() throws {
        // A fixed suite: a fresh name per run leaves an empty plist behind every time.
        let suite = "GlintCoreTests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let folder = FileManager.default.temporaryDirectory.appending(path: "GlintCoreTests-folder", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let first = Preferences(defaults: defaults)
        #expect(first.copyToClipboard)
        #expect(first.hotkeys[.captureArea] == HotkeyAction.captureArea.defaultCombo)
        #expect(first.saveFolder.path(percentEncoded: false).hasSuffix("/Pictures/Glint/"))
        #expect(first.bubbleCenter == nil)

        first.saveFolder = folder
        first.bubbleCenter = CGPoint(x: 12, y: 34)
        first.copyToClipboard = false
        first.imageFormat = .jpeg
        first.hotkeys[.captureWindow] = KeyCombo(keyCode: kVK_ANSI_W, modifiers: [.command, .option])

        let second = Preferences(defaults: defaults)
        #expect(!second.copyToClipboard)
        #expect(second.imageFormat == .jpeg)
        #expect(second.hotkeys[.captureWindow] == KeyCombo(keyCode: kVK_ANSI_W, modifiers: [.command, .option]))
        #expect(second.saveFolder.resolvingSymlinksInPath() == folder.resolvingSymlinksInPath())
        #expect(second.bubbleCenter == CGPoint(x: 12, y: 34))
    }
}
