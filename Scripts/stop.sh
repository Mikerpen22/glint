#!/usr/bin/env bash
# Stops the Glint instance this checkout started, if it is still running.
cd "$(dirname "$0")/.."
if [[ -f build/glint.pid ]]; then
  pid="$(cat build/glint.pid)"
  # The pid may belong to another process by now if Glint already quit.
  ps -p "$pid" -o comm= | grep -q Glint && kill "$pid" 2>/dev/null
  rm -f build/glint.pid
fi
