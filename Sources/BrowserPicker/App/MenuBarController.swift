import AppKit

@MainActor
protocol MenuBarActions: AnyObject {
    func showChooser()
    func refreshBrowsers()
    func revealRulesFile()
    func quit()
}

@MainActor
final class MenuBarController {
    private let statusItem: NSStatusItem
    private weak var actions: MenuBarActions?
    private var appearanceObservation: NSObjectProtocol?

    init(actions: MenuBarActions) {
        self.actions = actions
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.menu = buildMenu()
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor in self?.updateMenuBarImage() }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.updateMenuBarImage() }
        }
    }

    func refreshStatusItem() {
        updateMenuBarImage()
    }

    private func updateMenuBarImage() {
        guard let button = statusItem.button else { return }
        let image = NSImage(systemSymbolName: "arrow.triangle.branch", accessibilityDescription: "Browser Picker")
        image?.isTemplate = true
        button.image = image
        button.toolTip = "Browser Picker"
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        let title = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Browser Picker"

        let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        menu.addItem(NSMenuItem(title: "Open Chooser…", action: #selector(openChooser), keyEquivalent: "o"))
        menu.addItem(NSMenuItem(title: "Refresh Browsers", action: #selector(refreshBrowsers), keyEquivalent: "r"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Reveal Rules File", action: #selector(revealRules), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "About \(title)", action: #selector(showAbout), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit \(title)", action: #selector(quit), keyEquivalent: "q"))

        for item in menu.items where item.action != nil {
            item.target = self
        }
        return menu
    }

    @objc private func openChooser() { actions?.showChooser() }
    @objc private func refreshBrowsers() { actions?.refreshBrowsers() }
    @objc private func revealRules() { actions?.revealRulesFile() }
    @objc private func quit() { actions?.quit() }

    @objc private func showAbout() {
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Browser Picker"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let credits = """
        Pick a browser and profile for each link.

        Based on Choose Browser by Siddharth Jaiswal.
        """
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: name,
            .applicationVersion: version,
            .version: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1",
            .credits: NSAttributedString(string: credits),
        ])
    }
}
