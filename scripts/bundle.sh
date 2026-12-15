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

# Now playing for every player (YouTube in a browser, Podcasts…): see Vendor/mediaremote-adapter/VENDOR.md.
ADAPTER_SRC="Vendor/mediaremote-adapter"
ADAPTER_DIR="$APP/Contents/Resources/MediaRemoteAdapter"
mkdir -p "$ADAPTER_DIR/MediaRemoteAdapter.framework"
clang -dynamiclib -fobjc-arc -fvisibility=default -O2 \
  -arch arm64 -arch x86_64 -mmacosx-version-min=14.0 \
  -I"$ADAPTER_SRC/include" -I"$ADAPTER_SRC/src" \
  "$ADAPTER_SRC"/src/adapter/*.m "$ADAPTER_SRC"/src/private/*.m "$ADAPTER_SRC"/src/utility/*.m \
  -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
  -install_name @rpath/MediaRemoteAdapter.framework/MediaRemoteAdapter \
  -o "$ADAPTER_DIR/MediaRemoteAdapter.framework/MediaRemoteAdapter"
cp "$ADAPTER_SRC/bin/mediaremote-adapter.pl" "$ADAPTER_DIR/mediaremote-adapter.pl"
cp Resources/adapter-guard.pl "$ADAPTER_DIR/adapter-guard.pl"

echo "Built $APP ($CONFIG)"
