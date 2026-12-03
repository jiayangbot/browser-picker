#!/usr/bin/env bash
# Builds Browser Picker.app from the SPM executable.
# Usage: ./Scripts/build_app.sh [debug|release]   (default: release)

set -euo pipefail

CONFIG="${1:-release}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

case "$CONFIG" in
    debug)
        echo "==> swift build -c debug"
        swift build -c debug
        BIN_PATH="$(swift build -c debug --show-bin-path)"
        ;;
    release)
        echo "==> swift build -c release --arch arm64 --arch x86_64"
        swift build -c release --arch arm64 --arch x86_64
        BIN_PATH="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
        ;;
    *)
        echo "usage: $0 [debug|release]" >&2
        exit 1
        ;;
esac

APP="$ROOT/build/Browser Picker.app"
CONTENTS="$APP/Contents"

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"

cp "$BIN_PATH/BrowserPicker" "$CONTENTS/MacOS/BrowserPicker"
cp "$ROOT/Resources/Info.plist" "$CONTENTS/Info.plist"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"
fi

codesign --force --sign - "$APP"

echo "==> built $APP"
