import Foundation

enum RuleType: String, Codable {
    case domain
    case regex
    case sourceApp
}

enum RuleAction: Codable, Hashable {
    case always
    case once
    case neverAsk
}

struct Rule: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    let type: RuleType
    let pattern: String
    let targetBrowserId: String
    let targetProfileDirectory: String?
}

final class RulesEngine {
    let rulesFileURL: URL
    private(set) var rules: [Rule] = []
    private(set) var recents: [LaunchTargetRef] = []

    struct LaunchTargetRef: Codable, Hashable {
        let browserId: String
        let profileDirectory: String?
        var timestamp: Date
    }

    init() {
        let support = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("BrowserPicker", isDirectory: true)
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        rulesFileURL = support.appendingPathComponent("rules.json")
        load()
    }

    func match(url: URL, in registry: BrowserRegistry) -> LaunchTarget? {
        guard let host = url.host?.lowercased() else { return nil }
        for rule in rules where rule.type == .domain {
            if host == rule.pattern || host.hasSuffix("." + rule.pattern) {
                return resolve(rule, registry: registry)
            }
        }
        for rule in rules where rule.type == .regex {
            if let re = try? NSRegularExpression(pattern: rule.pattern),
               re.firstMatch(in: url.absoluteString, range: NSRange(location: 0, length: (url.absoluteString as NSString).length)) != nil {
                return resolve(rule, registry: registry)
            }
        }
        return nil
    }

    private func resolve(_ rule: Rule, registry: BrowserRegistry) -> LaunchTarget? {
        guard let browser = registry.browser(id: rule.targetBrowserId) else { return nil }
        let profile = (registry.profilesByBrowser[browser.id] ?? []).first { $0.directory == rule.targetProfileDirectory }
        return LaunchTarget(browser: browser, profile: profile)
    }

    func addRule(_ rule: Rule) {
        let stored: Rule
        if rule.type == .domain {
            stored = Rule(
                type: .domain,
                pattern: rule.pattern.lowercased(),
                targetBrowserId: rule.targetBrowserId,
                targetProfileDirectory: rule.targetProfileDirectory
            )
        } else {
            stored = rule
        }
        rules.removeAll { $0.type == stored.type && $0.pattern == stored.pattern }
        rules.append(stored)
        save()
    }

    func recordRecent(target: LaunchTarget) {
        let ref = LaunchTargetRef(browserId: target.browser.id, profileDirectory: target.profile?.directory, timestamp: Date())
        recents.removeAll { $0.browserId == ref.browserId && $0.profileDirectory == ref.profileDirectory }
        recents.insert(ref, at: 0)
        if recents.count > 8 { recents = Array(recents.prefix(8)) }
        save()
    }

    private struct Persisted: Codable {
        var rules: [Rule]
        var recents: [LaunchTargetRef]
    }

    private func load() {
        guard let data = try? Data(contentsOf: rulesFileURL),
              let decoded = try? JSONDecoder().decode(Persisted.self, from: data) else { return }
        rules = decoded.rules
        recents = decoded.recents
    }

    private func save() {
        let p = Persisted(rules: rules, recents: recents)
        if let data = try? JSONEncoder().encode(p) {
            try? data.write(to: rulesFileURL, options: .atomic)
        }
    }
}
