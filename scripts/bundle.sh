#!/bin/bash
# Builds NotchIsland and wraps the binary into build/NotchIsland.app.
# Usage: scripts/bundle.sh [debug|release]   (default: release)
#        VERSION=1.2.3 scripts/bundle.sh release   (sets the app's version; used by releases)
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

# Check the version before anything is built or removed.
if [[ -n "${VERSION:-}" && ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "VERSION must look like 1.2.3" >&2
  exit 64
fi
if [[ ! "${BUILD_NUMBER:-1}" =~ ^[0-9]+$ ]]; then
  echo "BUILD_NUMBER must be a whole number" >&2
  exit 64
fi

swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/NotchIsland.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/NotchIsland" "$APP/Contents/MacOS/NotchIsland"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
if [[ -n "${VERSION:-}" ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER:-1}" "$APP/Contents/Info.plist"
  # Marks a release build: only these check GitHub for a newer version on their own.
  /usr/libexec/PlistBuddy -c "Add :NotchIslandReleaseBuild bool true" "$APP/Contents/Info.plist"
fi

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
