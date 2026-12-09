#!/bin/bash
# Builds MacTweaks and assembles build/MacTweaks.app, with the Finder extension embedded.
# To sign with another certificate: CODESIGN_IDENTITY="Apple Development: ..." scripts/build-app.sh
set -euo pipefail

cd "$(dirname "$0")/.."

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

APP="build/MacTweaks.app"
EXT="$APP/Contents/PlugIns/MacTweaksFinder.appex"
EXT_SRC="Extensions/FinderExtension"
EXT_BUILD=".build/finder-extension"
TARGET="$(uname -m)-apple-macosx13.0"

rm -rf "$APP" "$EXT_BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$EXT/Contents/MacOS" "$EXT_BUILD"
cp "$BIN_DIR/MacTweaks" "$APP/Contents/MacOS/MacTweaks"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# The extension is linked as an app extension, which SwiftPM cannot do, so it is built here.
# Everything it links must also be compiled with -application-extension.
swiftc -O -target "$TARGET" -application-extension -parse-as-library \
    -emit-library -static -emit-module -module-name NewItemCore \
    -emit-module-path "$EXT_BUILD/NewItemCore.swiftmodule" -o "$EXT_BUILD/libNewItemCore.a" \
    Sources/NewItemCore/*.swift
swiftc -O -target "$TARGET" -application-extension -parse-as-library -module-name MacTweaksFinder \
    -I "$EXT_BUILD" -L "$EXT_BUILD" -lNewItemCore -framework FinderSync \
    -Xlinker -e -Xlinker _NSExtensionMain \
    -o "$EXT/Contents/MacOS/MacTweaksFinder" "$EXT_SRC"/*.swift
cp "$EXT_SRC/Info.plist" "$EXT/Contents/Info.plist"

# A stable identity keeps the Accessibility permission valid across rebuilds;
# ad-hoc signing ("-") makes macOS ask for it again after every build.
LOCAL_IDENTITY="DockLock Local Signing"
if [ -z "${CODESIGN_IDENTITY:-}" ]; then
    if security find-certificate -c "$LOCAL_IDENTITY" >/dev/null 2>&1; then
        CODESIGN_IDENTITY="$LOCAL_IDENTITY"
    else
        CODESIGN_IDENTITY="-"
    fi
fi
# Inside out: the extension (sandboxed, as Finder requires) first, then the app.
# Strip Finder/iCloud extended attributes so codesign does not reject the bundle as detritus.
xattr -cr "$APP"
# Developer ID builds require Hardened Runtime and a secure timestamp for Apple notarization.
SIGN_FLAGS=(--force --sign "$CODESIGN_IDENTITY")
if [[ "$CODESIGN_IDENTITY" == "Developer ID Application:"* ]]; then
    SIGN_FLAGS+=(--options runtime --timestamp)
fi
codesign "${SIGN_FLAGS[@]}" --entitlements "$EXT_SRC/FinderExtension.entitlements" "$EXT"
codesign "${SIGN_FLAGS[@]}" "$APP"
codesign --verify --deep --strict "$APP"
echo "Signed with: $CODESIGN_IDENTITY"

echo "Created: $APP"
