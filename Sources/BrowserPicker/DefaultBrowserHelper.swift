import AppKit

enum DefaultBrowserHelper {
    static var bundleIdentifier: String {
        Bundle.main.bundleIdentifier ?? "io.github.jiayangbot.browserpicker"
    }

    static var isDefaultBrowser: Bool {
        for scheme in ["http", "https"] {
            guard
                let probe = URL(string: "\(scheme)://example.com"),
                let appURL = NSWorkspace.shared.urlForApplication(toOpen: probe),
                let handler = Bundle(url: appURL)?.bundleIdentifier
            else { return false }
            if handler != bundleIdentifier { return false }
        }
        return true
    }

    @MainActor
    static func requestBecomeDefault(completion: @escaping @MainActor () -> Void) {
        let appURL = Bundle.main.bundleURL
        NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "http") { httpError in
            if httpError != nil {
                Task { @MainActor in
                    openSystemDefaultBrowserSettings()
                    completion()
                }
                return
            }
            NSWorkspace.shared.setDefaultApplication(at: appURL, toOpenURLsWithScheme: "https") { httpsError in
                Task { @MainActor in
                    if httpsError != nil {
                        openSystemDefaultBrowserSettings()
                    }
                    completion()
                }
            }
        }
    }

    @MainActor
    static func openSystemDefaultBrowserSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.general?DefaultBrowser") {
            NSWorkspace.shared.open(url)
        }
    }

    @MainActor
    static func confirmDefaultOrProceed(pendingURL: URL?) -> Bool {
        guard !isDefaultBrowser else { return true }

        let alert = NSAlert()
        alert.messageText = "Set Browser Picker as default browser?"
        alert.informativeText = """
        Links from other apps open in the current default browser until Browser Picker is your default browser. \
        Rules and the picker only run for http(s) URLs handled by Browser Picker.
        """
        alert.addButton(withTitle: "Make Default")
        alert.addButton(withTitle: "Not Now")
        alert.alertStyle = .informational

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            requestBecomeDefault {
                if isDefaultBrowser, let pendingURL {
                    NSWorkspace.shared.open(pendingURL)
                }
            }
            return false
        default:
            return false
        }
    }
}
