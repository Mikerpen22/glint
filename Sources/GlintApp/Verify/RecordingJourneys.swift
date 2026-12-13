#if DEBUG
import AppKit
import AVFoundation
import Carbon.HIToolbox
import GlintCore
import ImageIO

enum RecordingJourneys {
    static let mp4WithoutCursor: (Preferences) -> Void = { $0.recordCursor = false }
    static let gifWithoutCursor: (Preferences) -> Void = { preferences in
        preferences.recordingFormat = .gif
        preferences.recordCursor = false
    }

    typealias Frame = (pixels: Pixels, time: Double)

    static func mp4Recording(_ v: Verifier) async throws {
        let (file, rect) = try await record(seconds: 3, as: "mp4", in: v)
        let asset = AVURLAsset(url: file)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            return v.check("recording has video", expected: "a video track", observed: "none", false)
        }
        let size = try await track.load(.naturalSize)
        let codec = try await track.load(.formatDescriptions).first.map(CMFormatDescriptionGetMediaSubType)
        v.check("video codec", expected: "H.264", observed: codec == kCMVideoCodecType_H264 ? "H.264" : codec.map { "\($0)" } ?? "none", codec == kCMVideoCodecType_H264)
        let scale = v.fixture.scale
        v.expect("video size", "\(Int(size.width))×\(Int(size.height))", equals: "\(Int(rect.width * scale))×\(Int(rect.height * scale))")
        let duration = try await asset.load(.duration).seconds
        v.check("duration", expected: "2.5–4 s for a 3 s recording", observed: String(format: "%.2f s", duration), (2.5...4).contains(duration))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var frames: [Frame] = []
        var first: CGImage?
        for time in stride(from: 0.25, through: duration - 0.2, by: 0.1) {
            let frame = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600))
            first = first ?? frame.image
            frames.append((Pixels(frame.image), frame.actualTime.seconds))
        }
        checkClip(frames, pixelsPerPoint: CGFloat(size.width) / rect.width, in: v, label: "mp4")
        if let first { v.keepEvidence(first, as: "frame") }
    }

    static func gifRecording(_ v: Verifier) async throws {
        let (file, rect) = try await record(seconds: 3, as: "gif", in: v)
        try await Task.sleep(for: .milliseconds(500))
        v.expect("only the GIF is kept", v.savedFiles().map(\.pathExtension), equals: ["gif"])
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else {
            return v.check("GIF decodes", expected: "a GIF", observed: file.lastPathComponent, false)
        }
        let count = CGImageSourceGetCount(source)
        v.check("GIF frames", expected: "≥ 20 frames for 3 s", observed: "\(count)", count >= 20)
        let delays = (0..<count).map { index -> Double in
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            return (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0
        }
        v.check("GIF plays as long as it was recorded", expected: "2.5–4 s", observed: String(format: "%.2f s", delays.reduce(0, +)), (2.5...4).contains(delays.reduce(0, +)))
        let decoded = (0..<count).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
        v.check("every GIF frame decodes", expected: "\(count)", observed: "\(decoded.count)", decoded.count == count && count > 0)
        guard decoded.count == count, let first = decoded.first else { return }
        let aspect = Double(first.width) / Double(first.height)
        v.check("GIF keeps the area's shape", expected: String(format: "%.2f", rect.width / rect.height), observed: String(format: "%.2f", aspect), abs(aspect - rect.width / rect.height) < 0.1)
        let frames = decoded.enumerated().map { index, image in (Pixels(image), delays[..<index].reduce(0, +)) }
        checkClip(frames, pixelsPerPoint: CGFloat(first.width) / rect.width, in: v, label: "gif")
        v.keepEvidence(first, as: "frame")
    }

    private static func record(seconds: Double, as format: String, in v: Verifier) async throws -> (URL, CGRect) {
        let rect = v.fixture.motionFrame
        try await v.requireFixtureOnTop(covering: rect)
        v.coordinator.perform(.recordScreen)
        try await CaptureJourneys.selectArea(rect, in: v)
        await v.driver.settle(.milliseconds(500))
        try await v.requireFixtureOnTop(covering: rect)
        try await v.driver.key(kVK_Return, "\r")
        _ = try await v.waitFor("the recording to start", timeout: 8) { v.coordinator.isRecording ? true : nil }
        try await Task.sleep(for: .seconds(2.4 + seconds))
        v.coordinator.perform(.recordScreen)
        let file = try await v.waitFor("the finished \(format)", timeout: 20) { v.savedFiles().first { $0.pathExtension == format } }
        return (file, rect)
    }

    static func barOffset(in pixels: Pixels, pixelsPerPoint: CGFloat, fixture: FixtureSpec) -> CGFloat? {
        let (colorTolerance, widthSlack, blendedColumns): (Int, CGFloat, Int) = (24, 3, 2)
        let columns = (0..<pixels.width).map { x -> Character in
            let colors = stride(from: 0, to: pixels.height, by: 2).map { pixels.color(x: x, y: $0) }
            if colors.allSatisfy({ $0.matches(fixture.bar, within: colorTolerance) }) { return "b" }
            if colors.allSatisfy({ $0.matches(fixture.strip, within: colorTolerance) }) { return "s" }
            return "?"
        }
        guard let start = columns.firstIndex(of: "b"), let end = columns.lastIndex(of: "b"),
              columns[start...end].allSatisfy({ $0 == "b" }),
              abs(CGFloat(end - start + 1) - fixture.barWidth * pixelsPerPoint) <= widthSlack,
              columns.indices.allSatisfy({ columns[$0] != "?" || ($0 >= start - blendedColumns && $0 <= end + blendedColumns) })
        else { return nil }
        return CGFloat(start) / pixelsPerPoint
    }

    static func checkClip(_ frames: [Frame], pixelsPerPoint: CGFloat, in v: Verifier, label: String) {
        func bar(_ pixels: Pixels) -> CGFloat? { barOffset(in: pixels, pixelsPerPoint: pixelsPerPoint, fixture: v.fixture) }
        let bars = frames.compactMap { bar($0.pixels) }
        v.check("\(label) every sampled frame shows only the fixture's strip", expected: "\(frames.count) of \(frames.count)", observed: "\(bars.count) of \(frames.count)", bars.count == frames.count && frames.count >= 4)
        let patched = frames[0].pixels.painting(CGRect(x: 8, y: 8, width: 16, height: 16), RGB(220, 40, 40))
        v.control("\(label) strip check rejects a frame with another window's patch", rejectedBy: "patched frame") {
            v.check("patched frame shows only the fixture's strip", expected: "a strip frame", observed: bar(patched) == nil ? "not a strip frame" : "a strip frame", bar(patched) != nil)
        }
        guard bars.count == frames.count, frames.count >= 2 else { return }

        let travel = v.fixture.motionFrame.width - v.fixture.barWidth
        let elapsed = frames.map { $0.time - frames[0].time }
        let steps = zip(bars, bars.dropFirst()).map { ($1 - $0 + travel).truncatingRemainder(dividingBy: travel) }
        let travelled = steps.reduce(into: [0.0]) { $0.append(($0.last ?? 0) + $1) }
        func judge(_ speed: Double, _ name: String) {
            let misses = zip(travelled, elapsed).compactMap { moved, time -> String? in
                let expected = speed * time
                return abs(moved - expected) <= max(6, expected * 0.08) ? nil : String(format: "%.0f pt by %.2f s, expected %.0f", moved, time, expected)
            }
            v.check(name, expected: "every frame within 8% or 6 pt of the bar's speed", observed: misses.isEmpty ? "all match" : misses.joined(separator: "; "), misses.isEmpty)
        }
        judge(v.fixture.barSpeed, "\(label) bar motion matches the frame times from start to end")
        v.control("\(label) motion check rejects a 20% slower clock", rejectedBy: "slow clock") { judge(v.fixture.barSpeed * 0.8, "slow clock") }
        func judgeStalls(_ steps: [Double], _ name: String) {
            let stalls = zip(steps, zip(elapsed, elapsed.dropFirst())).filter { step, times in step < v.fixture.barSpeed * (times.1 - times.0) / 2 }.count
            v.check(name, expected: "no frame repeats its neighbor", observed: stalls == 0 ? "moves every time" : "\(stalls) of \(steps.count) stalled", stalls == 0)
        }
        judgeStalls(steps, "\(label) the bar moves between every pair of frames")
        v.control("\(label) stall check rejects a repeated frame", rejectedBy: "repeated frame") { judgeStalls([0] + Array(steps.dropFirst()), "repeated frame") }
    }
}
#endif
