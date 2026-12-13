#!/usr/bin/env bash
# Renders Mac App Store screenshots at 2880×1800 from demo states on the synthetic desktop.
#   Scripts/store-shots.sh [out-dir]     # default build/appstore/<appearance>; APPEARANCE=dark for a dark set
# Every state here draws DemoScene over the whole display, menu bar included, so no part of the
# real screen ends up in a screenshot. Quit any other running copy of Glint first, or its bubble
# lands in the shots.
set -euo pipefail
cd "$(dirname "$0")/.."
export APPEARANCE="${APPEARANCE:-light}" FULL_SIZE=1
out="${1:-build/appstore/$APPEARANCE}"; raw="$out/raw"
mkdir -p "$raw"
# The overlay demo draws on the focused display, but --screen captures the main one.
swift -e 'import AppKit; exit(NSScreen.screens.count == 1 ? 0 : 1)' \
  || { echo "store-shots: disconnect other displays first" >&2; exit 1; }

snap() { Scripts/snap.sh "$1" "$raw/$2.png" 3 ${3:-} > /dev/null; }
snap overlay:adjust area --screen
snap overlay:hover window --screen
snap shell:card-hover cards --screen
snap bubble:expanded bubble --screen
snap bubble:rest desktop --screen
snap editor:annotated editor
snap shell:onboarding-welcome welcome

compose() { swift Scripts/store-shot.swift "$@"; }
compose "$out/1-area.png" "$raw/area.png" center
compose "$out/2-window.png" "$raw/window.png" center
compose "$out/3-cards.png" "$raw/cards.png" leading
compose "$out/4-editor.png" "$raw/desktop.png" center "$raw/editor.png"
compose "$out/5-bubble.png" "$raw/bubble.png" trailing
compose "$out/6-welcome.png" "$raw/desktop.png" center "$raw/welcome.png"
ls "$out"/*.png
