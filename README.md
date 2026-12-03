<img src="docs/icon.png" width="128" alt="Browser Picker icon">

# Browser Picker

macOS menu-bar app that picks a browser and Chrome profile for each link. URL rules skip the picker for hosts you already routed.

Click an `http` or `https` link, choose an installed browser and profile, or save a rule for that host. Rules and recents are stored in `~/Library/Application Support/BrowserPicker/rules.json`.

## Install

Requires macOS 26 or later on Apple silicon (M1 or newer). Intel Macs are not supported.


Download the DMG from [Releases](https://github.com/jiayangbot/browser-picker/releases), open it, and drag **Browser Picker** to **Applications**.

The build is ad-hoc signed. On first launch, right-click the app and choose **Open**, or run:

```bash
xattr -dr com.apple.quarantine "/Applications/Browser Picker.app"
```

## Default browser

**System Settings → Desktop & Dock → Default web browser → Browser Picker**

## Build from source

macOS 26+ on Apple silicon, Xcode 26+ (Swift 6.2).

```bash
git clone https://github.com/jiayangbot/browser-picker.git
cd browser-picker
./Scripts/make_dmg.sh
```

That writes `build/BrowserPicker-1.1.0.dmg`. A debug app is `./Scripts/build_app.sh debug`.

## Credit

Based on Choose Browser by Siddharth Jaiswal (https://github.com/sdrth/choose-browser).

## License

[MIT](./LICENSE)
