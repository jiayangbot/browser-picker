import AppKit

@main
struct BrowserPickerMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = BrowserPickerApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class BrowserPickerApp: NSObject, NSApplicationDelegate, MenuBarActions {
    private var chooserController: ChooserWindowController?
    private var settingsController: SettingsWindowController?
    private var menuBar: MenuBarController?
    private let browserRegistry = BrowserRegistry()
    private let launcher = Launcher()
    private let rules = RulesEngine()
    private let history = HistoryStore()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURLEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBarController(actions: self)
        menuBar?.refreshStatusItem()
        browserRegistry.refresh()
        if CommandLine.arguments.contains("--show-chooser") {
            showChooser()
        }
        let askedKey = "askedDefaultBrowser"
        if !DefaultBrowserHelper.isDefaultBrowser, !UserDefaults.standard.bool(forKey: askedKey) {
            UserDefaults.standard.set(true, forKey: askedKey)
            DispatchQueue.main.async { _ = DefaultBrowserHelper.confirmDefaultOrProceed(pendingURL: nil) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func showChooser() {
        present(url: URL(string: "https://example.com")!)
    }

    func showSettings() {
        if settingsController == nil {
            settingsController = SettingsWindowController(registry: browserRegistry, rules: rules, history: history)
        }
        settingsController?.show()
    }

    func refreshBrowsers() {
        browserRegistry.refresh()
    }

    func quit() {
        NSApp.terminate(nil)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { route(url: url) }
    }

    @objc func handleGetURLEvent(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        guard let urlString = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: urlString) else { return }
        route(url: url)
    }

    private func route(url: URL) {
        if NSEvent.modifierFlags.contains(.option) {
            present(url: url)
            return
        }
        if let target = rules.match(url: url, in: browserRegistry) {
            history.record(url: url, browserId: target.browser.id, profileDirectory: target.profile?.directory, via: .rule)
            launcher.launch(url: url, target: target)
            return
        }
        if let target = history.learnedLaunchTarget(for: url, registry: browserRegistry) {
            history.record(url: url, browserId: target.browser.id, profileDirectory: target.profile?.directory, via: .learned)
            launcher.launch(url: url, target: target)
            return
        }
        present(url: url)
    }

    private func present(url: URL) {
        if chooserController == nil {
            chooserController = ChooserWindowController(
                registry: browserRegistry,
                launcher: launcher,
                rules: rules,
                history: history,
                onSettings: { [weak self] in self?.showSettings() }
            )
        }
        chooserController?.present(url: url)
    }
}
