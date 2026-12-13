<p align="center"><img src="docs/icon.png" width="128" height="128" alt="Glint icon"></p>

# Glint

A native macOS app for screenshots and screen recordings. It lives in the menu bar, captures an area, a window or the whole screen, and gives you a floating preview to copy, save, annotate, pin or drag into any app. It is free, open source and keeps everything on your Mac.

![Selecting an area, then marking up the capture from its preview card](docs/capture.gif)

- **Capture** an area, a window or the full screen. The screen freezes the moment you start, so open menus and tooltips stay in the shot and crops are pixel exact.
- **Drag the capture bubble** onto any window to capture it, or click it for the capture actions. It floats on the edge of the screen.
- **Preview cards** after every capture: copy, save, annotate, pin, or drag the file into another app.
- **Markup editor** with arrows, shapes, text, pen, highlighter, step counters, pixelate, spotlight, crop and a background frame.
- **Pin** any capture above every window.
- **Copy text** from anything on screen with on-device OCR.
- **Record** an area or a display to MP4 or GIF, with click highlights, system audio and microphone.

![Opening the capture bubble, then dragging it onto a window to capture it](docs/bubble.gif)

## Shortcuts

| Action | Default |
| :-- | :-- |
| Capture Area | ⌥⇧⌘4 (press Space to pick a window instead) |
| Capture Fullscreen | ⌥⇧⌘3 |
| Record Screen | ⌥⇧⌘5 (press again to stop) |
| Capture Text | ⌥⇧⌘2 |
| Capture Window, Capture Previous Area | not set |

Change any of them in Settings › Shortcuts. The defaults leave macOS's own ⇧⌘3, ⇧⌘4 and ⇧⌘5 alone. To give those keys to Glint, turn them off first in System Settings › Keyboard › Keyboard Shortcuts › Screenshots.

## Privacy

Glint has no network code, analytics or crash reporting, so nothing you capture leaves your Mac. It runs in the App Sandbox and saves only to Pictures › Glint or a folder you choose. [PRIVACY.md](PRIVACY.md) has the details.

## Build from source

You need macOS 26 or later on Apple silicon, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/Mikerpen22/glint.git && cd glint
Scripts/install.sh    # builds a Release copy into /Applications/Glint.app and opens it
```

On first launch Glint walks you through Screen Recording permission, a first capture and the bubble. Builds are signed ad hoc, so macOS asks for the permission again after every rebuild. [CONTRIBUTING.md](CONTRIBUTING.md) shows how to sign with your own team instead.

## Develop

```bash
Scripts/run.sh        # builds a Debug copy and launches it; log at build/glint.log
Scripts/test.sh       # unit tests
Scripts/verify.sh     # drives real user flows against a synthetic window and checks the results
```

To work in Xcode, run `xcodegen generate` and open `Glint.xcodeproj`. [CONTRIBUTING.md](CONTRIBUTING.md) covers setup, how the code is organized and pull requests.

## License

[MIT](LICENSE)
