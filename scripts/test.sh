#!/bin/bash
# Runs the test suite. With only Command Line Tools installed, the Swift Testing framework
# lives outside the default search path, so it is passed explicitly; with Xcode (as on CI)
# it is found on its own.
set -euo pipefail
cd "$(dirname "$0")/.."
FRAMEWORKS="$(xcode-select -p)/Library/Developer/Frameworks"
if [[ -d "$FRAMEWORKS/Testing.framework" ]]; then
  exec swift test \
    -Xswiftc -F -Xswiftc "$FRAMEWORKS" \
    -Xlinker -F -Xlinker "$FRAMEWORKS" \
    -Xlinker -rpath -Xlinker "$FRAMEWORKS" "$@"
fi
exec swift test "$@"
