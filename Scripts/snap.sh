#!/usr/bin/env bash
# Opens one demo surface and screenshots it, for reviewing Glint's own UI.
#   Scripts/snap.sh <surface> [out.png] [seconds-to-wait] [--screen]
# Surfaces: see DemoSurface.swift, or `<module>:<state>` for a module's own demo states.
# By default only the frontmost window of this run is captured, so nothing else on the
# person's screen can leak in. --screen captures the whole display: use it only for states
# that cover the screen with DemoScene (the overlay, shell:cards, bubble states).
# APPEARANCE=dark (or light) renders the app in that appearance; the system setting is untouched.
# FULL_SIZE=1 keeps the capture at full resolution instead of scaling it down to 1800 px.
set -euo pipefail
cd "$(dirname "$0")/.."
surface="$1"; out="${2:-build/snaps/${surface//:/-}.png}"; wait="${3:-2}"; mode="${4:-}"
mkdir -p "$(dirname "$out")"
Scripts/run.sh --demo "$surface" ${APPEARANCE:+--appearance "$APPEARANCE"} > /dev/null
# Never leave the synthetic desktop covering someone's screen, even when a capture fails.
trap Scripts/stop.sh EXIT
sleep "$wait"
if [[ "$mode" == "--screen" ]]; then
  screencapture -x -m "$out"
else
  id="$(swift Scripts/window-id.swift "$(cat build/glint.pid)")"
  screencapture -x -o -l"$id" "$out"
fi
[[ -n "${FULL_SIZE:-}" ]] || sips -Z 1800 "$out" > /dev/null
echo "$out"
