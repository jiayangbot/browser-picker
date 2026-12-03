import AppKit
import Foundation

final class Launcher {
    func launch(url: URL, target: LaunchTarget) {
        let browser = target.browser
        switch browser.family {
        case .safari, .firefox, .unknown:
            openWithoutProfile(url: url, browser: browser)
        case .chromium:
            if let profile = target.profile {
                openChromium(url: url, browser: browser, profile: profile)
            } else {
                openWithoutProfile(url: url, browser: browser)
            }
        }
    }

    private func openWithoutProfile(url: URL, browser: Browser) {
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        NSWorkspace.shared.open([url], withApplicationAt: browser.bundleURL, configuration: cfg) { _, error in
            if let error { NSLog("BrowserPicker: open failed: \(error)") }
        }
    }

    /// Chrome-family browsers ignore `--profile-directory` when the URL arrives as an
    /// Apple Event. Put profile + URL on argv via `open -na`. If that profile already
    /// has a window, omit `--new-window` so the browser opens a tab there.
    private func openChromium(url: URL, browser: Browser, profile: Profile) {
        guard case .chromium(let vendor) = browser.family else { return }
        let userDataRoot = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent(vendor.supportDirectory, isDirectory: true)
        let profileAlreadyOpen = ChromiumLocalState
            .openProfileDirectories(inUserDataRoot: userDataRoot)
            .contains(profile.directory)

        NSLog("BrowserPicker: open \(url.absoluteString) in \(browser.name) profile=\(profile.directory) existingWindow=\(profileAlreadyOpen)")
        do {
            try ChromeLauncher.launch(
                applicationPath: browser.bundleURL.path,
                profileDirectory: profile.directory,
                url: url,
                newWindowIfCold: !profileAlreadyOpen
            )
        } catch {
            NSLog("BrowserPicker: chromium launch failed: \(error)")
            openWithoutProfile(url: url, browser: browser)
        }
    }
}
