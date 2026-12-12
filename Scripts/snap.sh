#!/usr/bin/env bash
# Opens one demo surface and screenshots it, for reviewing Glint's own UI.
#   Scripts/snap.sh <surface> [out.png] [seconds-to-wait] [--window]
# Surfaces: see DemoSurface.swift. --window captures only Glint's frontmost window.
set -euo pipefail
cd "$(dirname "$0")/.."
surface="$1"; out="${2:-build/snaps/$surface.png}"; wait="${3:-2}"; mode="${4:-}"
mkdir -p "$(dirname "$out")"
Scripts/run.sh --demo "$surface" > /dev/null
sleep "$wait"
if [[ "$mode" == "--window" ]]; then
  id="$(swift Scripts/window-id.swift Glint)"
  screencapture -x -o -l"$id" "$out"
else
  screencapture -x -m "$out"
fi
pkill -x Glint 2>/dev/null || true
sips -Z 1800 "$out" > /dev/null
echo "$out"
