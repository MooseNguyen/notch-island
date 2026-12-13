#!/bin/bash
# Runs the test suite. With only Command Line Tools installed, the Swift Testing
# framework lives outside the default search path, so it is passed explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
FRAMEWORKS="$(xcode-select -p)/Library/Developer/Frameworks"
exec swift test \
  -Xswiftc -F -Xswiftc "$FRAMEWORKS" \
  -Xlinker -F -Xlinker "$FRAMEWORKS" \
  -Xlinker -rpath -Xlinker "$FRAMEWORKS" "$@"
