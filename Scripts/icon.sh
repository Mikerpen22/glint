#!/usr/bin/env bash
# Renders App/AppIcon.icon with Icon Composer's ictool in every macOS appearance (512 pt) and
# at Dock and Finder sizes, so icon changes can be reviewed as PNGs. Prints the output folder.
set -euo pipefail
cd "$(dirname "$0")/.."
ictool="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
out=build/icon
mkdir -p "$out"
render() { "$ictool" App/AppIcon.icon --export-image --output-file "$out/$1.png" --platform macOS --rendition "$2" --width "$3" --height "$3" --scale 2 > /dev/null; }
for appearance in Default Dark ClearLight ClearDark TintedLight TintedDark; do render "$appearance" "$appearance" 512; done
for size in 128 64 32 16; do render "Default-$size" Default "$size"; done
echo "$out"
