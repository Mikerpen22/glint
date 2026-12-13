#!/usr/bin/env bash
# Drives Glint's user flows end to end against a synthetic fixture window and checks the results.
#   Scripts/verify.sh [journey ...]        default: every journey, in the app's order
# Each journey runs in a fresh Glint process with scratch preferences. Results and evidence go to
# build/verify/{results,evidence}. Exit code: 0 when every journey is VERIFIED, 1 otherwise.
# Glint's overlay and the fixture appear on screen while it runs. Real input that could change a
# journey's outcome makes it INCONCLUSIVE, and an inconclusive journey runs once more.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
out=build/verify
limit=90

app="$(Scripts/build.sh | tail -1)" || exit 1
swiftc -O -o build/fixture Scripts/fixture.swift || exit 1
# The sandboxed app reads and writes only inside its container, so the outputs live there.
container="$HOME/Library/Containers/$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")/Data"
[[ -d $container ]] || "$app/Contents/MacOS/Glint" --verify list > /dev/null
rm -rf "$out" "$container/verify" && mkdir -p "$container/verify" && ln -s "$container/verify" "$out"

build/fixture "$out/fixture.json" 1800 > "$out/fixture.log" 2>&1 &
fixture=$!
disown "$fixture"
child=
trap 'kill $child "$fixture" 2>/dev/null; [[ -n $child ]] && wait $child 2>/dev/null; rm -rf "$out/saved" "$out/tmp"' EXIT
mkdir -p "$out/tmp"
export TMPDIR="$PWD/$out/tmp/"
for _ in $(seq 50); do [[ -s "$out/fixture.json" ]] && break; sleep 0.1; done
[[ -s "$out/fixture.json" ]] || { echo "fixture never started"; exit 1; }
sleep 0.5

glint=("$app/Contents/MacOS/Glint" --fixture "$PWD/$out/fixture.json" --out "$PWD/$out")
"${glint[@]}" --verify doctor || { echo "doctor failed: fix the FAIL lines above and rerun"; exit 1; }
if [[ $# -gt 0 ]]; then journeys=("$@"); else IFS=$'\n' read -r -d '' -a journeys < <("${glint[@]}" --verify list); fi

run() {
  "${glint[@]}" --verify "$1" > "$out/$1.log" 2>&1 &
  child=$!
  local waited=0 code
  while kill -0 "$child" 2>/dev/null && (( waited < limit * 10 )); do sleep 0.1; waited=$((waited + 1)); done
  if kill -0 "$child" 2>/dev/null; then kill "$child"; wait "$child" 2>/dev/null; child=; return 124; fi
  wait "$child"; code=$?
  child=
  return $code
}

failed=0
for journey in "${journeys[@]}"; do
  for attempt in 1 2; do
    run "$journey"; code=$?
    [[ $code -eq 2 && $attempt -eq 1 ]] || break
  done
  case $code in 0) verdict=VERIFIED ;; 1) verdict="NOT VERIFIED" ;; 2) verdict=INCONCLUSIVE ;; 124) verdict="TIMED OUT after ${limit}s" ;; *) verdict="CRASHED ($code)" ;; esac
  [[ $code -eq 0 ]] || { failed=1; rm -f "$out/evidence/$journey-"*; }
  note="$(plutil -extract note raw "$out/results/$journey.json" 2>/dev/null)"
  printf '%-14s %s%s\n' "$journey" "$verdict" "${note:+  ($note)}"
done
echo "results: $out/results  evidence: $out/evidence"
exit $failed
