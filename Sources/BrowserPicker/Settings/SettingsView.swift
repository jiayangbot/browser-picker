import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var rules: RulesEngine
    @ObservedObject var history: HistoryStore
    @ObservedObject var registry: BrowserRegistry
    let configFolder: URL
    @State private var page: Page = .rules

    enum Page: String, CaseIterable, Identifiable, Hashable {
        case rules, history, learned, general

        var id: String { rawValue }

        var title: String {
            switch self {
            case .rules: "Rules"
            case .history: "History"
            case .learned: "Learned"
            case .general: "General"
            }
        }

        var symbol: String {
            switch self {
            case .rules: "arrow.triangle.branch"
            case .history: "clock"
            case .learned: "sparkles"
            case .general: "gearshape"
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                ForEach(Page.allCases) { page in
                    Label(page.title, systemImage: page.symbol)
                        .tag(page)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
        } detail: {
            detail
                .navigationTitle(page.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder
    private var detail: some View {
        switch page {
        case .rules:
            RulesSettingsView(rules: rules, history: history, registry: registry)
        case .history:
            HistorySettingsView(rules: rules, history: history, registry: registry)
        case .learned:
            LearnedSettingsView(rules: rules, history: history, registry: registry)
        case .general:
            GeneralSettingsView(history: history, configFolder: configFolder)
        }
    }
}

private struct RulesSettingsView: View {
    @ObservedObject var rules: RulesEngine
    @ObservedObject var history: HistoryStore
    @ObservedObject var registry: BrowserRegistry
    @State private var testURL = ""
    @State private var selection = Set<Rule.ID>()

    var body: some View {
        VStack(spacing: 0) {
            testBar
            Divider()
            if rules.rules.isEmpty {
                emptyState
            } else {
                Table(rules.rules, selection: $selection) {
                    TableColumn("Pattern") { rule in
                        PatternCell(pattern: rule.pattern) { pattern in
                            var copy = rule
                            copy.pattern = pattern
                            rules.update(copy)
                        }
                    }
                    TableColumn("Opens in") { rule in
                        TargetPicker(
                            registry: registry,
                            browserId: rule.targetBrowserId,
                            profileDirectory: rule.targetProfileDirectory
                        ) { browserId, profileDirectory in
                            var copy = rule
                            copy.targetBrowserId = browserId
                            copy.targetProfileDirectory = profileDirectory
                            rules.update(copy)
                        }
                    }
                    .width(min: 180, ideal: 240)
                    TableColumn("Enabled") { rule in
                        Toggle("Enabled", isOn: Binding(
                            get: { rule.enabled },
                            set: { enabled in
                                var copy = rule
                                copy.enabled = enabled
                                rules.update(copy)
                            }
                        ))
                        .labelsHidden()
                    }
                    .width(70)
                }
                .tableStyle(.inset(alternatesRowBackgrounds: true))
                .onDeleteCommand { deleteSelected() }
            }
            Divider()
            HStack {
                ControlGroup {
                    Button(action: addRule) {
                        Image(systemName: "plus")
                    }
                    .help("Add Rule")
                    Button(action: deleteSelected) {
                        Image(systemName: "minus")
                    }
                    .help("Remove Rule")
                    .disabled(selection.isEmpty)
                }
                .controlSize(.small)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    private var testBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Test URL", text: $testURL, prompt: Text("https://github.com/acme/repo"))
                .textFieldStyle(.roundedBorder)
            Text(verdict)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Text("No rules yet")
                .font(.headline)
            Text("A pattern is a host, or a host and path. * is a wildcard. github.com/acme/* matches that owner, acme.atlassian.net/* matches any path on that host, and *.example.com matches the apex and its subdomains. The most specific pattern wins.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var verdict: String {
        let trimmed = testURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Type a URL to see which rule matches." }
        guard let url = URLPatterns.url(fromTestString: trimmed) else { return "Enter a URL to test." }
        if let rule = rules.matchingRule(for: url) {
            let name = registry.targetName(browserId: rule.targetBrowserId, profileDirectory: rule.targetProfileDirectory)
            return "\(rule.pattern) → \(name)"
        }
        if let learned = history.learnedChoice(for: url) {
            let name = registry.targetName(browserId: learned.browserId, profileDirectory: learned.profileDirectory)
            return "Learned: \(name)"
        }
        return "No rule — picker will ask"
    }

    private func addRule() {
        let target = registry.launchTargets().first
        let id = rules.add(Rule(
            type: .urlPattern,
            pattern: "",
            targetBrowserId: target?.browser.id ?? "",
            targetProfileDirectory: target?.profile?.directory
        ))
        selection = [id]
    }

    private func deleteSelected() {
        rules.delete(ids: selection)
        selection.removeAll()
    }
}

private struct PatternCell: View {
    let pattern: String
    var onCommit: (String) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("example.com/*", text: $draft)
            .textFieldStyle(.plain)
            .font(.system(.body, design: .monospaced))
            .focused($focused)
            .onAppear { draft = pattern }
            .onChange(of: pattern) { _, new in
                if !focused { draft = new }
            }
            .onSubmit { commit() }
            .onChange(of: focused) { _, isFocused in
                if !isFocused { commit() }
            }
    }

    private func commit() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            draft = pattern
            return
        }
        guard trimmed != pattern else { return }
        onCommit(trimmed)
    }
}

private struct TargetPicker: View {
    @ObservedObject var registry: BrowserRegistry
    let browserId: String
    let profileDirectory: String?
    var onChange: (String, String?) -> Void

    private var targets: [LaunchTarget] { registry.launchTargets() }

    private var currentID: String {
        if let profileDirectory { return "\(browserId)#\(profileDirectory)" }
        return browserId
    }

    var body: some View {
        Picker("Opens in", selection: Binding(
            get: { currentID },
            set: { newID in
                guard let target = targets.first(where: { $0.id == newID }) else { return }
                onChange(target.browser.id, target.profile?.directory)
            }
        )) {
            if !browserId.isEmpty, !targets.contains(where: { $0.id == currentID }) {
                Text(registry.targetName(browserId: browserId, profileDirectory: profileDirectory))
                    .tag(currentID)
            }
            ForEach(targets) { target in
                Label {
                    Text(target.displayName)
                } icon: {
                    if let icon = target.browser.icon {
                        Image(nsImage: icon)
                    } else {
                        Image(systemName: "globe")
                    }
                }
                .tag(target.id)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
    }
}

private struct HistorySettingsView: View {
    @ObservedObject var rules: RulesEngine
    @ObservedObject var history: HistoryStore
    @ObservedObject var registry: BrowserRegistry
    @State private var query = ""
    @State private var selection: HistoryEntry.ID?
    @State private var confirmClear = false

    var body: some View {
        Group {
            if history.entries.isEmpty {
                centered(
                    title: "No links yet",
                    message: "Links you open are listed here while Save link history is on."
                )
            } else if filtered.isEmpty {
                centered(title: "No matches", message: "No saved links match this search.")
            } else {
                List(filtered, selection: $selection) { entry in
                    row(entry)
                        .contextMenu { actions(entry) }
                        .tag(entry.id)
                }
                .listStyle(.inset)
                .onDeleteCommand {
                    if let selection { history.delete(id: selection) }
                }
            }
        }
        .searchable(text: $query, prompt: "Search history")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Clear History…") { confirmClear = true }
                    .disabled(history.entries.isEmpty)
            }
        }
        .alert("Clear History?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { history.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes every saved link. Rules stay.")
        }
    }

    private var filtered: [HistoryEntry] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return history.entries }
        return history.entries.filter { entry in
            entry.url.lowercased().contains(needle)
                || entry.scope.lowercased().contains(needle)
                || entry.via.rawValue.contains(needle)
                || viaLabel(entry.via).lowercased().contains(needle)
                || registry.targetName(browserId: entry.browserId, profileDirectory: entry.profileDirectory)
                    .lowercased()
                    .contains(needle)
        }
    }

    private func row(_ entry: HistoryEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(entry.date, format: .relative(presentation: .named))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 108, alignment: .leading)
                .lineLimit(1)
            Text(entry.url)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(entry.url)
            Spacer(minLength: 8)
            Text(registry.targetName(browserId: entry.browserId, profileDirectory: entry.profileDirectory))
                .lineLimit(1)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 180, alignment: .trailing)
            ViaBadge(via: entry.via)
            Menu {
                actions(entry)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 28)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func actions(_ entry: HistoryEntry) -> some View {
        let name = registry.targetName(browserId: entry.browserId, profileDirectory: entry.profileDirectory)
        Button("Always open \(entry.scope) in \(name)") { makeRule(entry) }
        Button("Copy URL") { copy(entry) }
        Divider()
        Button("Delete", role: .destructive) { history.delete(id: entry.id) }
    }

    private func makeRule(_ entry: HistoryEntry) {
        rules.add(
            Rule(
                type: .urlPattern,
                pattern: entry.scope,
                targetBrowserId: entry.browserId,
                targetProfileDirectory: entry.profileDirectory
            ),
            replaceSamePattern: true
        )
    }

    private func copy(_ entry: HistoryEntry) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(entry.url, forType: .string)
    }
}

private struct LearnedSettingsView: View {
    @ObservedObject var rules: RulesEngine
    @ObservedObject var history: HistoryStore
    @ObservedObject var registry: BrowserRegistry

    var body: some View {
        let routes = history.learnedRoutes()
        if !history.learnFromHistory {
            centered(
                title: "Learning is off",
                message: "Turn on Learn from history in General. After repeated choices, Browser Picker opens that browser directly."
            )
        } else if routes.isEmpty {
            centered(
                title: "Nothing learned yet",
                message: "After you pick the same browser for a scope a few times, it shows up here. Make it a rule, or forget it to be asked again."
            )
        } else {
            List(routes) { route in
                HStack(spacing: 12) {
                    Text(route.scope)
                        .font(.system(.body, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "arrow.right")
                        .foregroundStyle(.secondary)
                    Text(registry.targetName(browserId: route.browserId, profileDirectory: route.profileDirectory))
                        .lineLimit(1)
                    Spacer()
                    Text("\(route.count) choices")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Button("Make Rule") { makeRule(route) }
                    Button("Forget") { history.forget(scope: route.scope) }
                }
                .padding(.vertical, 4)
            }
            .listStyle(.inset)
        }
    }

    private func makeRule(_ route: LearnedRoute) {
        rules.add(
            Rule(
                type: .urlPattern,
                pattern: route.scope,
                targetBrowserId: route.browserId,
                targetProfileDirectory: route.profileDirectory
            ),
            replaceSamePattern: true
        )
    }
}

private struct GeneralSettingsView: View {
    @ObservedObject var history: HistoryStore
    let configFolder: URL
    @State private var isDefault = false

    var body: some View {
        Form {
            Section {
                Toggle("Save link history", isOn: $history.saveHistory)
                Toggle("Learn from history", isOn: $history.learnFromHistory)
                Stepper(value: $history.learnThreshold, in: 2...5) {
                    Text("Learn after \(history.learnThreshold) same choices")
                }
            }
            Section("Default Browser") {
                LabeledContent("Status") {
                    Text(isDefault ? "Browser Picker is the default browser" : "Not the default browser")
                }
                Button("Make Default") {
                    DefaultBrowserHelper.requestBecomeDefault {
                        isDefault = DefaultBrowserHelper.isDefaultBrowser
                    }
                }
                .disabled(isDefault)
            }
            Section {
                Button("Open Config Folder") {
                    NSWorkspace.shared.open(configFolder)
                }
            } footer: {
                Text("Hold ⌥ Option when clicking a link to always choose.")
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .onAppear { isDefault = DefaultBrowserHelper.isDefaultBrowser }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isDefault = DefaultBrowserHelper.isDefaultBrowser
        }
    }
}

private struct ViaBadge: View {
    let via: HistoryVia

    var body: some View {
        Text(viaLabel(via))
            .font(.system(size: 10, weight: .medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(.quaternary))
    }
}

private func viaLabel(_ via: HistoryVia) -> String {
    switch via {
    case .picker: "Picker"
    case .rule: "Rule"
    case .learned: "Learned"
    }
}

private func centered(title: String, message: String) -> some View {
    VStack(spacing: 8) {
        Text(title)
            .font(.headline)
        Text(message)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(24)
}
