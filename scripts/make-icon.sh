#!/bin/bash
# Redraws Resources/AppIcon.icns from scripts/AppIcon.swift. Only needed after changing the
# drawing: the .icns is committed, and scripts/bundle.sh copies it into the app.
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/AppIcon.iconset"
swiftc -parse-as-library -o "$WORK/make-icon" scripts/AppIcon.swift Sources/NotchIslandKit/UI/NotchShape.swift
"$WORK/make-icon" "$WORK/AppIcon.iconset"
iconutil --convert icns --output Resources/AppIcon.icns "$WORK/AppIcon.iconset"
echo "Wrote Resources/AppIcon.icns"
