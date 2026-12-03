import AppKit
import SwiftUI

enum RememberChoice: Hashable {
    case once
    case pattern(String)

    var label: String {
        switch self {
        case .once: "Just once"
        case .pattern(let pattern): pattern
        }
    }
}

@MainActor
final class ChooserState: ObservableObject {
    @Published var url: URL?
    @Published var query: String = ""
    @Published var lockedBrowserNames: [String] = []
    @Published var targets: [LaunchTarget] = []
    @Published var recents: [LaunchTarget] = []
    @Published var selectedIndex: Int = 0
    @Published var rememberChoices: [RememberChoice] = [.once]
    @Published var rememberIndex: Int = 0
    @Published var usualTargetID: String?
    var onPick: ((LaunchTarget) -> Void)?
    var onCancel: (() -> Void)?
    var onSettings: (() -> Void)?

    var rememberChoice: RememberChoice {
        guard rememberChoices.indices.contains(rememberIndex) else { return .once }
        return rememberChoices[rememberIndex]
    }

    func cycleRemember() {
        guard !rememberChoices.isEmpty else { return }
        rememberIndex = (rememberIndex + 1) % rememberChoices.count
    }
}

struct ChooserView: View {
    @ObservedObject var state: ChooserState
    @FocusState private var searchFocused: Bool

    struct Section: Identifiable {
        let id: String
        let title: String
        let browser: Browser?
        let targets: [LaunchTarget]
    }

    enum Item: Identifiable {
        case header(Section)
        case target(LaunchTarget, index: Int, grouped: Bool)

        var id: String {
            switch self {
            case .header(let section): return "header#\(section.id)"
            case .target(let target, _, _): return "target#\(target.id)"
            }
        }

        var isTarget: Bool {
            if case .target = self { return true }
            return false
        }
    }

    var items: [Item] {
        var result: [Item] = []
        var index = 0
        for section in sections {
            let ungrouped = section.targets.count == 1 && section.targets[0].profile == nil
            if !ungrouped { result.append(.header(section)) }
            for target in section.targets {
                result.append(.target(target, index: index, grouped: !ungrouped))
                index += 1
            }
        }
        return result
    }

    var selectableRows: [LaunchTarget] {
        items.compactMap { item in
            guard case .target(let target, _, _) = item else { return nil }
            return target
        }
    }

    var sections: [Section] {
        let q = state.query.trimmingCharacters(in: .whitespaces).lowercased()
        if q.isEmpty {
            return groupedSections(for: state.targets)
        }
        let filtered = state.targets.filter { matchesQuery($0, q: q) }
        return groupedSections(for: filtered)
    }

    private func groupedSections(for targets: [LaunchTarget]) -> [Section] {
        var order: [String] = []
        var byBrowser: [String: [LaunchTarget]] = [:]
        var browsers: [String: Browser] = [:]
        for target in targets {
            if byBrowser[target.browser.id] == nil {
                order.append(target.browser.id)
                browsers[target.browser.id] = target.browser
            }
            byBrowser[target.browser.id, default: []].append(target)
        }
        return order.compactMap { id in
            guard let browser = browsers[id], let items = byBrowser[id], !items.isEmpty else { return nil }
            return Section(id: id, title: browser.name, browser: browser, targets: items)
        }
    }

    private func matchesQuery(_ target: LaunchTarget, q: String) -> Bool {
        if target.browser.name.lowercased().contains(q) { return true }
        if let p = target.profile {
            if p.displayName.lowercased().contains(q) { return true }
            if p.directory.lowercased().contains(q) { return true }
        }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            list
            Divider()
            footer
        }
        .frame(width: 480, height: 640)
        .background(VisualEffect().ignoresSafeArea())
        .onAppear { searchFocused = true }
        .onKeyPress { handleKey($0) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let url = state.url {
                Text(url.absoluteString)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if !state.lockedBrowserNames.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill").foregroundStyle(.orange)
                    Text("\(state.lockedBrowserNames.joined(separator: ", ")) profiles are hidden until Browser Picker has Full Disk Access.")
                        .font(.system(size: 11))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button("Allow…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_AllFiles") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .controlSize(.small)
                }
                .padding(8)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Remember")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Picker("Remember", selection: $state.rememberIndex) {
                    ForEach(state.rememberChoices.indices, id: \.self) { index in
                        Text(state.rememberChoices[index].label).tag(index)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .accessibilityLabel("Remember")
                .help("Save a rule for a pattern, or open this link once. ⌘R cycles the choice.")
            }
            TextField("Search browsers and profiles", text: Binding(
                get: { state.query },
                set: { newValue in
                    state.query = newValue
                    state.selectedIndex = 0
                }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 16))
            .focused($searchFocused)
            .onSubmit { commitSelection() }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var list: some View {
        let items = self.items
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(items) { item in
                        switch item {
                        case .header(let section):
                            sectionHeader(section)
                        case .target(let target, let index, let grouped):
                            row(target: target, index: index, grouped: grouped)
                        }
                    }
                    if !items.contains(where: \.isTarget) {
                        Text("No matches")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .padding(12)
                    }
                }
            }
            .onChange(of: state.selectedIndex) { _, new in
                guard let target = selectableRows[safe: new] else { return }
                proxy.scrollTo("target#\(target.id)", anchor: .center)
            }
        }
    }

    private func sectionHeader(_ section: Section) -> some View {
        HStack(spacing: 8) {
            if let browser = section.browser, let icon = browser.icon {
                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
            }
            Text(section.title.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private func row(target: LaunchTarget, index: Int, grouped: Bool) -> some View {
        let selected = index == state.selectedIndex
        return HStack(spacing: 12) {
            if grouped {
                Color.clear.frame(width: 24, height: 24)
            } else if let icon = target.browser.icon {
                Image(nsImage: icon).resizable().frame(width: 24, height: 24)
            } else {
                RoundedRectangle(cornerRadius: 5).fill(.secondary).frame(width: 24, height: 24)
            }
            if let p = target.profile {
                Text(p.displayName)
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else {
                Text(target.browser.name)
                    .font(.system(size: 16, weight: .medium))
            }
            Spacer(minLength: 8)
            if target.id == state.usualTargetID {
                Text("Usually")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.08)))
            }
            if index < 9 {
                Text("\(index + 1)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(.secondary.opacity(0.35))
                    )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.04))
        )
        .padding(.horizontal, 8)
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture { state.onPick?(target) }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Settings…") { state.onSettings?() }
                .buttonStyle(.link)
                .font(.system(size: 11))
            Spacer()
            Text("⌘R remember · ⌘, settings · ⏎ open · esc")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func commitSelection() {
        if let target = selectableRows[safe: state.selectedIndex] {
            state.onPick?(target)
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let items = selectableRows
        switch press.key {
        case .return:
            commitSelection(); return .handled
        case .escape:
            state.onCancel?(); return .handled
        case .downArrow:
            state.selectedIndex = min(state.selectedIndex + 1, max(0, items.count - 1)); return .handled
        case .upArrow:
            state.selectedIndex = max(state.selectedIndex - 1, 0); return .handled
        default:
            if let scalar = press.characters.unicodeScalars.first,
               let digit = Int(String(scalar)), digit >= 1, digit <= 9,
               !press.modifiers.contains(.command),
               state.query.isEmpty,
               let target = items[safe: digit - 1] {
                state.onPick?(target); return .handled
            }
            return .ignored
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
