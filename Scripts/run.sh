#!/usr/bin/env bash
# Builds and relaunches Glint. Extra arguments go to the app, e.g. `Scripts/run.sh --demo editor`.
# The binary runs as a child of this shell, so it borrows the terminal's Screen Recording grant.
set -euo pipefail
cd "$(dirname "$0")/.."
app="$(Scripts/build.sh)"
pkill -x Glint 2>/dev/null || true
nohup "$app/Contents/MacOS/Glint" "$@" > build/glint.log 2>&1 &
echo "Glint running (pid $!). Log: build/glint.log"
