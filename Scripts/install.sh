#!/usr/bin/env bash
# Builds a Release Glint.app, replaces /Applications/Glint.app with it and launches it.
# Debug builds use their own bundle id, so dev runs never share settings or shortcuts with this copy.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -project Glint.xcodeproj -scheme Glint -configuration Release \
  -derivedDataPath build/DerivedData -destination 'platform=macOS,arch=arm64' -quiet build >&2
built="$PWD/build/DerivedData/Build/Products/Release/Glint.app"
installed=/Applications/Glint.app

pkill -f "^$installed/Contents/MacOS/Glint" && while pgrep -f "^$installed/Contents/MacOS/Glint" >/dev/null; do sleep 0.2; done
rm -rf "$installed"
ditto "$built" "$installed"
# Finder and the Dock keep showing a replaced app's old icon until Launch Services rereads it.
touch "$installed"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$installed"
open "$installed"
echo "$installed"
