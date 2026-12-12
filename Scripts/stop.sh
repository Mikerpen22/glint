#!/usr/bin/env bash
# Stops the Glint instance this checkout started, if it is still running.
cd "$(dirname "$0")/.."
if [[ -f build/glint.pid ]]; then
  kill "$(cat build/glint.pid)" 2>/dev/null || true
  rm -f build/glint.pid
fi
