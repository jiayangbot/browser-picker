import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let registry: BrowserRegistry
    private let rules: RulesEngine
    private let history: HistoryStore
    private var window: NSWindow?
    private var didCenter = false

    init(registry: BrowserRegistry, rules: RulesEngine, history: HistoryStore) {
        self.registry = registry
        self.rules = rules
        self.history = history
        super.init()
    }

    func show() {
        registry.refresh()
        if window == nil {
            let root = SettingsView(
                rules: rules,
                history: history,
                registry: registry,
                configFolder: rules.rulesFileURL.deletingLastPathComponent()
            )
            let host = NSHostingController(rootView: root)
            let window = NSWindow(contentViewController: host)
            window.title = "Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 860, height: 560))
            window.minSize = NSSize(width: 720, height: 460)
            window.isReleasedWhenClosed = false
            window.delegate = self
            self.window = window
        }
        guard let window else { return }
        if !didCenter {
            window.center()
            didCenter = true
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}
