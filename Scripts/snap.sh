#!/usr/bin/env bash
# Opens one demo surface and screenshots it, for reviewing Glint's own UI.
#   Scripts/snap.sh <surface> [out.png] [seconds-to-wait] [--window]
# Surfaces: see DemoSurface.swift, or `<module>:<state>` for a module's own demo states.
# --window captures only the frontmost window of this run, so other apps can't leak in.
# APPEARANCE=dark (or light) renders the app in that appearance; the system setting is untouched.
set -euo pipefail
cd "$(dirname "$0")/.."
surface="$1"; out="${2:-build/snaps/${surface//:/-}.png}"; wait="${3:-2}"; mode="${4:-}"
mkdir -p "$(dirname "$out")"
Scripts/run.sh --demo "$surface" ${APPEARANCE:+--appearance "$APPEARANCE"} > /dev/null
sleep "$wait"
if [[ "$mode" == "--window" ]]; then
  id="$(swift Scripts/window-id.swift "$(cat build/glint.pid)")"
  screencapture -x -o -l"$id" "$out"
else
  screencapture -x -m "$out"
fi
Scripts/stop.sh
sips -Z 1800 "$out" > /dev/null
echo "$out"
