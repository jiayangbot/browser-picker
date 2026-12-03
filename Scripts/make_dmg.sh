#!/usr/bin/env bash
# Builds a release app, then a UDZO disk image with the app and an Applications symlink.
# Usage: ./Scripts/make_dmg.sh

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/Scripts/build_app.sh" release

VERSION="$(plutil -extract CFBundleShortVersionString raw "$ROOT/Resources/Info.plist")"
APP="$ROOT/build/Browser Picker.app"
DMG="$ROOT/build/BrowserPicker-${VERSION}.dmg"
TMP="$ROOT/build/BrowserPicker-${VERSION}.rw.dmg"

rm -f "$TMP" "$DMG"

KB="$(du -sk "$APP" | awk '{print $1}')"
MB="$(( (KB / 1024) + 32 ))"

hdiutil create -size "${MB}m" -fs HFS+ -volname "Browser Picker" -ov "$TMP" >/dev/null

ATTACH="$(hdiutil attach -readwrite -noverify -noautoopen "$TMP")"
MOUNT="$(printf '%s\n' "$ATTACH" | sed -n 's/.*\(\/Volumes\/.*\)$/\1/p' | tail -1)"
if [[ -z "$MOUNT" || ! -d "$MOUNT" ]]; then
    echo "failed to mount $TMP" >&2
    printf '%s\n' "$ATTACH" >&2
    exit 1
fi

cleanup() {
    hdiutil detach "$MOUNT" >/dev/null 2>&1 || hdiutil detach -force "$MOUNT" >/dev/null 2>&1 || true
}
trap cleanup EXIT

cp -R "$APP" "$MOUNT/"
ln -s /Applications "$MOUNT/Applications"
sync

trap - EXIT
hdiutil detach "$MOUNT" >/dev/null

hdiutil convert "$TMP" -format UDZO -o "$DMG" >/dev/null
rm -f "$TMP"

echo "==> $DMG"
