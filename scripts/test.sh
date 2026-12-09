#!/bin/bash
# Runs the unit tests. With only the Command Line Tools (no Xcode), the Swift Testing
# macro plugin is not on the default search path, so it is passed explicitly here.
set -euo pipefail

cd "$(dirname "$0")/.."

PLUGINS="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [ -d "$PLUGINS" ]; then
    swift test -Xswiftc -plugin-path -Xswiftc "$PLUGINS" "$@"
else
    swift test "$@"
fi
