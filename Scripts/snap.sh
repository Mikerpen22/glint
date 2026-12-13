#!/usr/bin/env bash
# Opens one demo surface and screenshots it, for reviewing Glint's own UI.
#   Scripts/snap.sh <surface> [out.png] [seconds-to-wait] [--screen]
# Surfaces: see DemoSurface.swift, or `<module>:<state>` for a module's own demo states.
# By default only the frontmost window of this run is captured, so nothing else on the
# person's screen can leak in. --screen captures the whole display, so it is refused for any
# state not listed below as covering the screen with DemoScene.
# APPEARANCE=dark (or light) renders the app in that appearance; the system setting is untouched.
# FULL_SIZE=1 keeps the capture at full resolution instead of scaling it down to 1800 px.
set -euo pipefail
cd "$(dirname "$0")/.."
surface="$1"; out="${2:-build/snaps/${surface//:/-}.png}"; wait="${3:-2}"; mode="${4:-}"
if [[ "$mode" == "--screen" ]]; then
  case "$surface" in
    overlay | overlay-window | overlay-recording | overlay:* | bubble:* | shell:card* | shell:recording-hover) ;;
    *) echo "snap: $surface doesn't cover the screen with DemoScene, so --screen would capture the real desktop" >&2; exit 1 ;;
  esac
  # The overlay draws on the focused display, but screencapture -m takes the main one.
  swift -e 'import AppKit; exit(NSScreen.screens.count == 1 ? 0 : 1)' \
    || { echo "snap: --screen needs a single display" >&2; exit 1; }
fi
mkdir -p "$(dirname "$out")"
Scripts/run.sh --demo "$surface" ${APPEARANCE:+--appearance "$APPEARANCE"} > /dev/null
# Never leave the synthetic desktop covering someone's screen, even when a capture fails.
trap Scripts/stop.sh EXIT
sleep "$wait"
if [[ "$mode" == "--screen" ]]; then
  # A mistyped state or a crash quits Glint, and the capture would then be the real desktop.
  kill -0 "$(cat build/glint.pid)" 2>/dev/null || { echo "snap: Glint quit before the capture" >&2; exit 1; }
  screencapture -x -m "$out"
else
  id="$(swift Scripts/window-id.swift "$(cat build/glint.pid)")"
  screencapture -x -o -l"$id" "$out"
fi
[[ -n "${FULL_SIZE:-}" ]] || sips -Z 1800 "$out" > /dev/null
echo "$out"
