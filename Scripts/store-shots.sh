#!/usr/bin/env bash
# Renders the Mac App Store screenshots (2880×1800) into build/appstore/1.png … 7.png.
#   Scripts/store-shots.sh
# Captures Glint's demo states on the synthetic desktop into build/appstore/raw, in the dark
# appearance and with the warm store wallpaper, then renders the slides in
# Scripts/store-art.html with headless Google Chrome. Quit any other running copy of Glint
# first, or its bubble lands in the shots.
set -euo pipefail
cd "$(dirname "$0")/.."
chrome="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
[[ -x "$chrome" ]] || { echo "store-shots: needs Google Chrome" >&2; exit 1; }
# The crops in store-art.html are in pixels of a 1920×1080 display at 2x.
swift -e 'import AppKit; let s = NSScreen.main; exit(s?.frame.size == CGSize(width: 1920, height: 1080) && s?.backingScaleFactor == 2 ? 0 : 1)' \
  || { echo "store-shots: the slide crops need a 1920×1080 display at 2x" >&2; exit 1; }
export APPEARANCE=dark FULL_SIZE=1 GLINT_DEMO_PALETTE=store
out=build/appstore; raw="$out/raw"
mkdir -p "$raw"
[[ -f build/icon/Default.png ]] || Scripts/icon.sh > /dev/null

snap() { Scripts/snap.sh "$1" "$raw/$2.png" 3 ${3:-} > /dev/null; }
snap overlay:adjust area --screen
snap bubble:expanded fan --screen
snap bubble:dragging drag --screen
snap shell:card-hover cards --screen
snap shell:recording-hover gif --screen
snap editor:annotated editor
snap shell:pin-hover pin
snap shell:onboarding-welcome welcome

profile="$(mktemp -d)"
for slide in 1 2 3 4 5 6 7; do
  "$chrome" --headless=new --user-data-dir="$profile" --disable-gpu --hide-scrollbars \
    --force-device-scale-factor=2 --window-size=1440,900 --virtual-time-budget=2000 \
    --screenshot="$out/$slide.png" "file://$PWD/Scripts/store-art.html#$slide" > /dev/null 2>&1
done
rm -rf "$profile"
ls "$out"/[1-7].png
