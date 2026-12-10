#!/bin/bash
# Package "ThatKey" as a double-click disk image: build/ThatKey-<version>.dmg
#
# The window shows one icon, "Install ThatKey" (installer/dmg/Install ThatKey.command), which
# copies the hidden ThatKey.app inside the image to /Library/Input Methods (or ~/Library/Input
# Methods if the user declines the password), clears the download quarantine flag and offers to
# log out. The clearing of the quarantine flag is what lets an UNSIGNED build run; once releases
# are Developer-ID signed and notarized the image can simply hold the app and an alias instead.
#
# Signing is optional and follows package-release.sh: set DEVELOPER_ID_APP to sign the app
# (and NOTARY_PROFILE to notarize it); otherwise the ad-hoc build from build-app.sh is used.
#
# Needs: hdiutil, osascript (Finder is scripted to lay the window out), python3 with Pillow,
# tiffutil, plus tools/build-app.sh's dependencies. Produces ./build/ThatKey-<version>.dmg.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$ROOT/build"
APP="$BUILD/ThatKey.app"
INSTALLER="$ROOT/installer/dmg/Install ThatKey.command"

# --- 1. Build the app -------------------------------------------------------
if [ -n "${DEVELOPER_ID_APP:-}" ]; then
  "$ROOT/tools/package-release.sh"
else
  "$ROOT/tools/build-app.sh"
fi
[ -d "$APP" ] || { echo "ERROR: expected $APP after build" >&2; exit 1; }

VERSION="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
VOLNAME="ThatKey $VERSION"
DMG="$BUILD/ThatKey-$VERSION.dmg"
RW="$BUILD/ThatKey-rw.dmg"
STAGE="$BUILD/dmg-stage"
echo "==> Version: $VERSION"

# --- 2. Stage the contents --------------------------------------------------
rm -rf "$STAGE" "$RW" "$DMG"
mkdir -p "$STAGE/.background"
# Hidden (dot-prefixed) so the window shows just the installer; the script reads it from here.
/usr/bin/ditto --norsrc --noextattr "$APP" "$STAGE/.ThatKey.app"
cp "$INSTALLER" "$STAGE/Install ThatKey.command"
chmod +x "$STAGE/Install ThatKey.command"

python3 "$ROOT/tools/make-dmg-background.py" "$BUILD/dmg-bg" "v$VERSION"
tiffutil -cathidpicheck "$BUILD/dmg-bg.png" "$BUILD/dmg-bg@2x.png" -out "$STAGE/.background/background.tiff" >/dev/null
rm -f "$BUILD/dmg-bg.png" "$BUILD/dmg-bg@2x.png"

# --- 3. Writable image, then lay the Finder window out ----------------------
hdiutil create -quiet -srcfolder "$STAGE" -volname "$VOLNAME" -fs HFS+ -format UDRW -ov "$RW"
# Never leave a stale mount of the same volume name around (Finder would address the wrong one).
hdiutil detach "/Volumes/$VOLNAME" -quiet 2>/dev/null || true
ATTACH="$(hdiutil attach -readwrite -noverify -noautoopen "$RW")"
DEVICE="$(echo "$ATTACH" | awk '/Apple_HFS/ {print $1; exit}')"
MOUNT="/Volumes/$VOLNAME"
[ -d "$MOUNT" ] || { echo "ERROR: $MOUNT did not mount" >&2; exit 1; }

osascript <<EOF
tell application "Finder"
  tell disk "$VOLNAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 740, 500}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 96
    set text size of opts to 13
    set background picture of opts to file ".background:background.tiff"
    set position of item "Install ThatKey.command" of container window to {270, 190}
    update without registering applications
    delay 2
    close
  end tell
end tell
EOF
sync; sleep 1

hdiutil detach "$DEVICE" -quiet || hdiutil detach "$DEVICE" -force -quiet

# --- 4. Compress to the distributable image ---------------------------------
hdiutil convert "$RW" -quiet -format UDZO -imagekey zlib-level=9 -o "$DMG"
rm -rf "$RW" "$STAGE"

echo
echo "==================== DMG ===================="
echo "Version : $VERSION"
echo "DMG     : $DMG"
shasum -a 256 "$DMG"
echo "============================================="
