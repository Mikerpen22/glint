#!/usr/bin/env bash
# Runs the unit tests and prints only the summary lines and failures. The exit code is
# swift test's own, so a red run can't hide behind a pipe.
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swift test > build/test.log 2>&1
status=$?
sed 's/\x1b\[[0-9;]*m//g' build/test.log | grep -E "✘|error:|Test run with" || true
exit $status
