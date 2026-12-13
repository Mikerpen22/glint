#!/usr/bin/env bash
# Builds and relaunches Glint. Extra arguments go to the app, e.g. `Scripts/run.sh --demo editor`.
# The binary runs as a child of this shell, so it borrows the terminal's Screen Recording grant.
# Only the instance this checkout started (build/glint.pid) is replaced, so parallel
# checkouts never kill each other's runs.
set -euo pipefail
cd "$(dirname "$0")/.."
app="$(Scripts/build.sh)"
Scripts/stop.sh
nohup "$app/Contents/MacOS/Glint" "$@" > build/glint.log 2>&1 &
echo $! > build/glint.pid
echo "Glint running (pid $!). Log: build/glint.log"
