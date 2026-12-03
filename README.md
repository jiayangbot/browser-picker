<img src="docs/icon.png" width="128" alt="Browser Picker icon">

# Browser Picker

macOS menu-bar app that picks a browser and profile for each link.

Click an `http` or `https` link and choose an installed browser and profile. Rules and recents are stored in `~/Library/Application Support/BrowserPicker/rules.json`. Link history is stored in `history.json` next to it.

## Smart routing

A rule pattern is a host, or a host and a path. `*` is a wildcard. The scheme is ignored, and so is a leading `www.`. `github.com/acme/*` matches `https://github.com/acme/repo/pull/1`. `acme.atlassian.net/*` matches any path on that host. `*.example.com` matches that host and its subdomains. When several rules match, the one with the most literal characters wins.

The chooser has a **Remember** control under the link. **Just once** opens it and moves on. A pattern such as `github.com/acme/*` saves a rule for that pattern and opens the link. ⌘R cycles the choice.

With **Learn from history** on, if the last few choices for a scope (3 by default) all used the same browser, the next link opens there. Hold ⌥ Option while clicking a link to always show the chooser.

**Settings…** (⌘,) edits rules, link history, learned routes, and these options.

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

That writes `build/BrowserPicker-1.2.0.dmg`. A debug app is `./Scripts/build_app.sh debug`.

## Credit

Based on Choose Browser by Siddharth Jaiswal (https://github.com/sdrth/choose-browser).

## License

[MIT](./LICENSE)
