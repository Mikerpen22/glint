<p align="center"><img src="docs/icon.png" width="128" height="128" alt="Glint icon"></p>

# Glint

A native macOS app for screenshots and screen recordings. It lives in the menu bar, captures an area, a window or the whole screen, and gives you a floating preview to copy, save, annotate, pin or drag into any app.

![The markup editor with arrows, a text label, step counters and pixelate](docs/editor.png)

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

## Privacy

Captures never leave your Mac. Glint has no network code, analytics or crash reporting. It runs in the App Sandbox, so it can write only to Pictures › Glint, where captures go by default, and to a folder you choose in Settings. See [SECURITY.md](SECURITY.md).

## Install

You need macOS 26 or later on Apple silicon, Xcode 26 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
git clone https://github.com/Mikerpen22/glint.git && cd glint
Scripts/install.sh    # builds a Release copy into /Applications/Glint.app and opens it
```

On first launch Glint walks you through Screen Recording permission, your first capture and the bubble. Grant the permission in System Settings › Privacy & Security › Screen & System Audio Recording, then let Glint relaunch. Builds are signed ad hoc, and macOS forgets an ad hoc app's permission each time it is rebuilt. To keep the permission, sign with your own team in `App/Local.xcconfig` (see [CONTRIBUTING.md](CONTRIBUTING.md)).

## Develop

```bash
Scripts/run.sh        # builds a Debug copy and launches it; log at build/glint.log
Scripts/test.sh       # unit tests
Scripts/verify.sh     # drives every user flow against a synthetic window and checks the files, clipboard and video
```

## License

[MIT](LICENSE)
