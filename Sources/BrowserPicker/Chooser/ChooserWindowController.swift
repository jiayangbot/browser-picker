import AppKit
import SwiftUI

@MainActor
final class ChooserWindowController: NSObject, NSWindowDelegate {
    private let registry: BrowserRegistry
    private let launcher: Launcher
    private let rules: RulesEngine
    private let history: HistoryStore
    private let onSettings: () -> Void
    private var window: NSWindow?
    private let state = ChooserState()
    private var closingFromPick = false
    private var outsideClickMonitor: Any?
    private var keyMonitor: Any?

    init(
        registry: BrowserRegistry,
        launcher: Launcher,
        rules: RulesEngine,
        history: HistoryStore,
        onSettings: @escaping () -> Void
    ) {
        self.registry = registry
        self.launcher = launcher
        self.rules = rules
        self.history = history
        self.onSettings = onSettings
        super.init()
    }

    func present(url: URL) {
        registry.refresh()
        let choices = history.pathChoices()
        let scopes = SmartScope.scopes(for: url, choices: choices)
        state.url = url
        state.query = ""
        registry.refresh()
        state.lockedBrowserNames = registry.lockedBrowserNames
        state.targets = registry.launchTargets()
        state.recents = rules.recents.compactMap { ref -> LaunchTarget? in
            registry.launchTarget(browserId: ref.browserId, profileDirectory: ref.profileDirectory)
        }
        state.rememberChoices = [.once] + scopes.map(RememberChoice.pattern)
        state.rememberIndex = 0
        state.usualTargetID = nil
        state.selectedIndex = 0
        if let scope = scopes.first,
           let usual = history.usualTarget(for: scope),
           let index = state.targets.firstIndex(where: {
               $0.browser.id == usual.browserId && $0.profile?.directory == usual.profileDirectory
           }) {
            state.selectedIndex = index
            state.usualTargetID = state.targets[index].id
        }
        state.onPick = { [weak self] target in
            guard let self else { return }
            self.closingFromPick = true
            if case .pattern(let pattern) = self.state.rememberChoice {
                self.rules.add(
                    Rule(
                        type: .urlPattern,
                        pattern: pattern,
                        targetBrowserId: target.browser.id,
                        targetProfileDirectory: target.profile?.directory
                    ),
                    replaceSamePattern: true
                )
            }
            self.history.record(
                url: url,
                browserId: target.browser.id,
                profileDirectory: target.profile?.directory,
                via: .picker
            )
            self.rules.recordRecent(target: target)
            self.close()
            self.launcher.launch(url: url, target: target)
            self.closingFromPick = false
        }
        state.onCancel = { [weak self] in self?.close() }
        state.onSettings = { [weak self] in self?.onSettings() }

        if window == nil {
            let host = NSHostingController(rootView: ChooserView(state: state))
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 480, height: 640),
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
        window.setContentSize(NSSize(width: 480, height: 640))
        window.center()
        startOutsideClickMonitor()
        startKeyMonitor()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !closingFromPick else { return }
        close()
    }

    private func startKeyMonitor() {
        stopKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let key = event.charactersIgnoringModifiers?.lowercased()
            let plainCommand = flags.contains(.command) && flags.intersection([.option, .control, .shift]).isEmpty
            guard plainCommand, key == "r" || key == ",", let windowNumber = event.window?.windowNumber else { return event }
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.window?.windowNumber == windowNumber else { return false }
                if key == "," { self.state.onSettings?() } else { self.state.cycleRemember() }
                return true
            }
            return handled ? nil : event
        }
    }

    private func stopKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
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
        stopKeyMonitor()
        window?.orderOut(nil)
    }
}
