# Security

Glint can see your screen, so a vulnerability in it matters. Report one privately: open the
repository's **Security** tab and choose **Report a vulnerability**. Please don't file a public
issue for it.

## What Glint does with your data

- Captures never leave your Mac. Glint has no network code, analytics or crash reporting.
- Screenshots are saved to Pictures › Glint, or to a folder you pick in Settings, and copied to
  the clipboard if Copy is on. Glint runs in the App Sandbox, so macOS stops it from writing
  anywhere else.
- The microphone is recorded only when you turn it on for a recording.
- Glint leaves its own windows (preview cards, the capture bubble) out of every capture.

## In scope

Anything that lets another app or a website use Glint's Screen Recording permission, makes
Glint capture or save without the person asking, writes outside the save folder and the
temporary folder, or exposes a capture to anyone but the person who took it.
