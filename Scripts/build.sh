#!/usr/bin/env bash
# Generates the Xcode project and builds Glint.app into build/. Prints the app's path.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -project Glint.xcodeproj -scheme Glint -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS,arch=arm64' -quiet build >&2
echo "$PWD/build/DerivedData/Build/Products/Debug/Glint.app"
