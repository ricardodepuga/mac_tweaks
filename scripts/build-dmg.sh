#!/bin/bash
# Builds MacTweaks.app (unless --skip-build is passed) and packages it into
# a drag-and-drop macOS installer at build/MacTweaks.dmg.
#
# Optional notarization (requires an Apple Developer ID Application certificate
# and a notarytool keychain profile created with `xcrun notarytool store-credentials`):
#   CODESIGN_IDENTITY="Developer ID Application: ..." \
#   NOTARY_PROFILE="mactweaks-notary" \
#   ./scripts/build-dmg.sh
set -euo pipefail

cd "$(dirname "$0")/.."

SKIP_BUILD=false
for arg in "$@"; do
    case "$arg" in
        --skip-build) SKIP_BUILD=true ;;
        *)
            echo "Usage: $0 [--skip-build]" >&2
            exit 1
            ;;
    esac
done

APP="build/MacTweaks.app"
DMG="build/MacTweaks.dmg"
VOL_NAME="MacTweaks"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

if [ "$SKIP_BUILD" = false ] || [ ! -d "$APP" ]; then
    ./scripts/build-app.sh
fi

STAGING="$(mktemp -d "${TMPDIR:-/tmp}/mactweaks-dmg.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT

ditto "$APP" "$STAGING/MacTweaks.app"
ln -s /Applications "$STAGING/Applications"

if [ -n "$NOTARY_PROFILE" ]; then
    cat <<'EOF' > "$STAGING/README.txt"
MacTweaks — Installation
========================

1. Drag MacTweaks.app into the Applications folder.
2. Open MacTweaks from Applications (it runs in the menu bar).
3. From the MacTweaks menu bar panel:
   - Grant Accessibility permission (for Dock Lock).
   - Enable the "MacTweaks New File & Folder" Finder extension.
EOF
else
    cat <<'EOF' > "$STAGING/README.txt"
MacTweaks — Installation
========================

1. Drag MacTweaks.app into the Applications folder.
2. Because this build is not notarized by Apple, macOS may block it or its
   Finder extension ("New File" / "New Folder"). Run this once in Terminal:

   xattr -dr com.apple.quarantine /Applications/MacTweaks.app && open /Applications/MacTweaks.app

3. From the MacTweaks menu bar panel:
   - Grant Accessibility permission (for Dock Lock).
   - Enable the "MacTweaks New File & Folder" Finder extension.
EOF
fi

rm -f "$DMG"
hdiutil create \
    -volname "$VOL_NAME" \
    -srcfolder "$STAGING" \
    -ov \
    -format UDZO \
    "$DMG"

if [ -n "${CODESIGN_IDENTITY:-}" ] && [[ "$CODESIGN_IDENTITY" == "Developer ID Application:"* ]]; then
    codesign --force --timestamp --sign "$CODESIGN_IDENTITY" "$DMG"
fi

if [ -n "$NOTARY_PROFILE" ]; then
    echo "Submitting $DMG for notarization (profile: $NOTARY_PROFILE)..."
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
    echo "Notarized and stapled: $DMG"
fi

echo "Created installer: $DMG"
