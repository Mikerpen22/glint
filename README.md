# Glint

A native macOS app for screenshots and screen recordings. It lives in the menu bar, captures an area, a window or the whole screen, and gives you a floating preview to copy, save, annotate, pin or drag into any app.

- **Capture** an area, a window or the full screen. The screen freezes the moment you start, so open menus and tooltips stay in the shot and crops are pixel exact.
- **Capture bubble.** A floating circle on the screen edge. Click it for the capture actions, or drag it onto any window to capture that window.
- **Preview cards** after every capture: copy, save, annotate, pin, or drag the file straight into another app.
- **Markup editor** with arrows, shapes, text, pen, highlighter, step counters, pixelate, spotlight, crop and a background frame.
- **Pin** any capture above every window.
- **Copy text** from anything on screen (on-device OCR).
- **Record** an area or a display to MP4 or GIF, with click highlights, system audio and microphone.

## Shortcuts

| Action | Default |
| :-- | :-- |
| Capture Area | ⌥⇧⌘4 (press Space to switch to window picking) |
| Capture Fullscreen | ⌥⇧⌘3 |
| Record Screen | ⌥⇧⌘5 (press again to stop) |
| Capture Text | ⌥⇧⌘2 |
| Capture Window | unassigned |

The defaults leave macOS's own ⇧⌘3/4/5 alone. To use those keys for Glint, turn the system shortcuts off in System Settings › Keyboard › Keyboard Shortcuts › Screenshots, then record them in Glint's Settings › Shortcuts.

## Requirements

- macOS 26 or later
- Xcode 26 or later (built with Xcode 27.2, Swift 6.4)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) to generate the Xcode project: `brew install xcodegen`
- An Apple Development signing identity. The team is set in `project.yml` (`DEVELOPMENT_TEAM`); change it to your own to build on another account. A stable signature keeps the Screen Recording permission across rebuilds.

## Build and run

```bash
Scripts/build.sh      # generates Glint.xcodeproj and builds build/DerivedData/.../Glint.app
Scripts/run.sh        # builds and launches; log at build/glint.log
swift test            # unit tests
Scripts/verify.sh     # drives every user flow against a synthetic window and checks the files, clipboard and video
```

To work in Xcode, run `xcodegen generate` and open `Glint.xcodeproj`. The project file is generated, so it is not committed.

On first launch Glint asks for Screen Recording permission. Grant it in System Settings › Privacy & Security › Screen & System Audio Recording, then relaunch Glint.

## For contributors

