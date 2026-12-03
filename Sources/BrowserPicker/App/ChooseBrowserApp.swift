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
    private var menuBar: MenuBarController?
    private let browserRegistry = BrowserRegistry()
    private let launcher = Launcher()
    private let rules = RulesEngine()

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
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func showChooser() {
        present(url: URL(string: "https://example.com")!)
    }

    func refreshBrowsers() {
        browserRegistry.refresh()
    }

    func revealRulesFile() {
        NSWorkspace.shared.activateFileViewerSelecting([rules.rulesFileURL])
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
        if url.scheme == "http" || url.scheme == "https", !DefaultBrowserHelper.isDefaultBrowser {
            _ = DefaultBrowserHelper.confirmDefaultOrProceed(pendingURL: url)
            return
        }
        if let target = rules.match(url: url, in: browserRegistry) {
            launcher.launch(url: url, target: target)
            return
        }
        present(url: url)
    }

    private func present(url: URL) {
        if chooserController == nil {
            chooserController = ChooserWindowController(registry: browserRegistry, launcher: launcher, rules: rules)
        }
        chooserController?.present(url: url)
    }
}
