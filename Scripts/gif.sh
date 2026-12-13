#!/usr/bin/env bash
# Records the README's demo GIFs: docs/capture.gif (select an area, open the card in the editor,
# mark it up) and docs/bubble.gif (the capture bubble's actions, then a drag onto a window).
#   Scripts/gif.sh [capture|bubble]      default: both
# Each movie holds only Glint's own windows over DemoScene: never the rest of the screen, and
# never the real cursor, which a drawn one stands in for. Glint covers the screen for about
# 15 seconds per GIF, so run it when nobody needs the Mac. The crops suit a 16:9 display.
# Needs ffmpeg (brew install ffmpeg).
set -euo pipefail
cd "$(dirname "$0")/.."
command -v ffmpeg > /dev/null || { echo "gif.sh needs ffmpeg (brew install ffmpeg)"; exit 1; }

app="$(Scripts/build.sh | tail -1)"
# The sandboxed app writes only inside its container.
container="$HOME/Library/Containers/$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")/Data"
[[ -d $container ]] || "$app/Contents/MacOS/Glint" --verify list > /dev/null
movie="$container/tmp/demo.mp4"
mkdir -p "$(dirname "$movie")"
trap Scripts/stop.sh EXIT

# <surface> <ffmpeg crop> <out.gif>. The demo ends its own take; 30 seconds means it got stuck.
record() {
  Scripts/stop.sh
  rm -f "$movie"
  "$app/Contents/MacOS/Glint" --demo "$1" --record "$movie" 30 --appearance dark > build/glint.log 2>&1 &
  echo $! > build/glint.pid
  wait "$!" || { echo "the $1 demo failed: see build/glint.log"; exit 1; }
  # One palette for the whole clip, and each frame stores only the rectangle that changed.
  # Ordered dithering keeps those rectangles small; error diffusion makes the file five times larger.
  ffmpeg -v error -y -i "$movie" -vf "fps=20,crop=$2,scale=1100:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=3:diff_mode=rectangle" -f gif build/demo.gif
  mv build/demo.gif "$3"
  echo "$3 ($(du -h "$3" | cut -f1 | tr -d ' '))"
}

capture() { record tour 'iw*3/4:ih:0:0' docs/capture.gif; }
bubble() { record bubble:tour 'iw*0.68:ih:iw*0.32:0' docs/bubble.gif; }
case "${1:-both}" in
  capture | bubble) "$1" ;;
  both) capture; bubble ;;
  *) echo "usage: Scripts/gif.sh [capture|bubble]"; exit 1 ;;
esac
