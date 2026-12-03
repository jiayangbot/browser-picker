import AppKit
import SwiftUI

@MainActor
final class ChooserWindowController: NSObject, NSWindowDelegate {
    private let registry: BrowserRegistry
    private let launcher: Launcher
    private let rules: RulesEngine
    private var window: NSWindow?
    private let state = ChooserState()
    private var closingFromPick = false
    private var outsideClickMonitor: Any?

    init(registry: BrowserRegistry, launcher: Launcher, rules: RulesEngine) {
        self.registry = registry
        self.launcher = launcher
        self.rules = rules
        super.init()
    }

    func present(url: URL) {
        registry.refresh()
        state.url = url
        state.query = ""
        state.targets = registry.launchTargets()
        state.recents = rules.recents.compactMap { ref -> LaunchTarget? in
            guard let browser = registry.browser(id: ref.browserId) else { return nil }
            let profile = (registry.profilesByBrowser[browser.id] ?? []).first { $0.directory == ref.profileDirectory }
            return LaunchTarget(browser: browser, profile: profile)
        }
        state.selectedIndex = 0
        state.onPick = { [weak self] target in
            guard let self else { return }
            self.closingFromPick = true
            self.rules.recordRecent(target: target)
            self.close()
            self.launcher.launch(url: url, target: target)
            self.closingFromPick = false
        }
        state.onCancel = { [weak self] in self?.close() }

        if window == nil {
            let host = NSHostingController(rootView: ChooserView(state: state))
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 400, height: 580),
                styleMask: [.titled, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            panel.titlebarAppearsTransparent = true
            panel.titleVisibility = .hidden
            panel.isMovableByWindowBackground = true
            panel.level = .floating
            panel.isFloatingPanel = true
            panel.hidesOnDeactivate = false
            panel.standardWindowButton(.closeButton)?.isHidden = true
            panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
            panel.standardWindowButton(.zoomButton)?.isHidden = true
            panel.contentViewController = host
            panel.delegate = self
            window = panel
        }
        guard let window else { return }
        window.setContentSize(NSSize(width: 400, height: 580))
        window.center()
        startOutsideClickMonitor()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !closingFromPick else { return }
        close()
    }

    private func startOutsideClickMonitor() {
        stopOutsideClickMonitor()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, let window = self.window, window.isVisible, !self.closingFromPick else { return }
                let click = NSEvent.mouseLocation
                if !window.frame.contains(click) {
                    self.close()
                }
            }
        }
    }

    private func stopOutsideClickMonitor() {
        if let outsideClickMonitor {
            NSEvent.removeMonitor(outsideClickMonitor)
            self.outsideClickMonitor = nil
        }
    }

    private func close() {
        stopOutsideClickMonitor()
        window?.orderOut(nil)
    }
}
