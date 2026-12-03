# Contributing

1. Fork, then branch from `main`.
2. `swift build` and `./Scripts/build_app.sh debug` to try it. The app lands in `build/Browser Picker.app`.
3. Open a pull request into `main` and fill in the template. CI must pass.

Only the maintainer (@jiayangbot) can merge. Keep changes small and focused.

## Release

Bump `CFBundleShortVersionString` in `Resources/Info.plist`, merge, then push a tag `vX.Y.Z`. CI builds the DMG and attaches it to a GitHub Release.

## Icon

```bash
swift Scripts/make_icon.swift icon.png
mkdir AppIcon.iconset
for s in 16 32 128 256 512; do sips -z $s $s icon.png --out AppIcon.iconset/icon_${s}x${s}.png; sips -z $((s*2)) $((s*2)) icon.png --out AppIcon.iconset/icon_${s}x${s}@2x.png; done
iconutil -c icns AppIcon.iconset -o Resources/AppIcon.icns
```
