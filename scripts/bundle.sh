#!/bin/bash
# Builds NotchIsland and wraps the binary into build/NotchIsland.app.
# Usage: scripts/bundle.sh [debug|release]   (default: release)
#
# The linker already ad-hoc signs the binary. Do not re-sign it with
# `codesign --sign -`: on some machines the re-signed binary is SIGKILLed at launch.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
if [[ "$CONFIG" != "debug" && "$CONFIG" != "release" ]]; then
  echo "usage: $0 [debug|release]" >&2
  exit 64
fi

swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/NotchIsland.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/NotchIsland" "$APP/Contents/MacOS/NotchIsland"
cp Resources/Info.plist "$APP/Contents/Info.plist"

echo "Built $APP ($CONFIG)"
