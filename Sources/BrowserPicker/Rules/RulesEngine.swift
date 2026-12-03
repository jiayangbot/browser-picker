import Combine
import Foundation

enum RuleType: String, Codable {
    case domain
    case regex
    case sourceApp
    case urlPattern
}

struct Rule: Codable, Hashable, Identifiable {
    var id: UUID
    var type: RuleType
    var pattern: String
    var targetBrowserId: String
    var targetProfileDirectory: String?
    var enabled: Bool

    init(
        id: UUID = UUID(),
        type: RuleType,
        pattern: String,
        targetBrowserId: String,
        targetProfileDirectory: String? = nil,
        enabled: Bool = true
    ) {
        self.id = id
        self.type = type
        self.pattern = pattern
        self.targetBrowserId = targetBrowserId
        self.targetProfileDirectory = targetProfileDirectory
        self.enabled = enabled
    }

    enum CodingKeys: String, CodingKey {
        case id, type, pattern, targetBrowserId, targetProfileDirectory, enabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        type = try container.decode(RuleType.self, forKey: .type)
        pattern = try container.decode(String.self, forKey: .pattern)
        targetBrowserId = try container.decode(String.self, forKey: .targetBrowserId)
        targetProfileDirectory = try container.decodeIfPresent(String.self, forKey: .targetProfileDirectory)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(type, forKey: .type)
        try container.encode(pattern, forKey: .pattern)
        try container.encode(targetBrowserId, forKey: .targetBrowserId)
        try container.encodeIfPresent(targetProfileDirectory, forKey: .targetProfileDirectory)
        try container.encode(enabled, forKey: .enabled)
    }
}

enum URLPatterns {
    static func url(fromTestString string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("://") {
            return URL(string: trimmed)
        }
        return URL(string: "https://\(trimmed)")
    }

    static func normalizeURL(_ url: URL) -> String? {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        return stripWWW(host) + normalizePath(url.path)
    }

    static func normalizePattern(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let scheme = text.range(of: "://") {
            text = String(text[scheme.upperBound...])
        }
        if let cut = text.firstIndex(where: { $0 == "?" || $0 == "#" }) {
            text = String(text[..<cut])
        }
        while text.count > 1, text.hasSuffix("/"), !text.hasSuffix("/*") {
            text.removeLast()
        }
        let host = hostPortion(text)
        let path = host.endIndex < text.endIndex ? String(text[host.endIndex...]) : ""
        return stripWWW(host) + path
    }

    static func hostPortion(_ pattern: String) -> String {
        guard let slash = pattern.firstIndex(of: "/") else { return pattern }
        return String(pattern[..<slash])
    }

    static func specificity(of pattern: String) -> Int {
        normalizePattern(pattern).reduce(into: 0) { count, character in
            if character != "*" { count += 1 }
        }
    }

    static func regexSpecificity(_ pattern: String) -> Int {
        let meta = CharacterSet(charactersIn: "\\.*+?^$|()[]{}")
        return pattern.unicodeScalars.reduce(into: 0) { count, scalar in
            if !meta.contains(scalar) { count += 1 }
        }
    }

    static func matches(pattern: String, url: URL) -> Bool {
        guard let key = normalizeURL(url) else { return false }
        return matches(pattern: pattern, key: key)
    }

    static func matches(pattern raw: String, key: String) -> Bool {
        let pattern = normalizePattern(raw)
        guard !pattern.isEmpty, !key.isEmpty else { return false }
        if matchesKey(pattern, key) { return true }
        if pattern.hasPrefix("*.") {
            let apex = String(pattern.dropFirst(2))
            if !apex.isEmpty, matchesKey(apex, key) { return true }
        }
        return false
    }

    private static func matchesKey(_ pattern: String, _ key: String) -> Bool {
        if globMatch(pattern, key) { return true }
        if !pattern.contains("/"), globMatch(pattern + "/*", key) { return true }
        if pattern.hasSuffix("/*"), key == String(pattern.dropLast(2)) { return true }
        return false
    }

    static func globMatch(_ pattern: String, _ text: String) -> Bool {
        let pattern = Array(pattern)
        let text = Array(text)
        var memo: [Int: Bool] = [:]

        func visit(_ i: Int, _ j: Int) -> Bool {
            let key = i * (text.count + 1) + j
            if let cached = memo[key] { return cached }
            let matched: Bool
            if i == pattern.count {
                matched = j == text.count
            } else if pattern[i] == "*" {
                var next = i
                while next < pattern.count, pattern[next] == "*" { next += 1 }
                if next == pattern.count {
                    matched = true
                } else {
                    var at = j
                    var found = false
                    while at <= text.count {
                        if visit(next, at) {
                            found = true
                            break
                        }
                        at += 1
                    }
                    matched = found
                }
            } else if j < text.count, pattern[i] == text[j] {
                matched = visit(i + 1, j + 1)
            } else {
                matched = false
            }
            memo[key] = matched
            return matched
        }

        return visit(0, 0)
    }

    private static func stripWWW(_ host: String) -> String {
        guard host.hasPrefix("www.") else { return host }
        let rest = String(host.dropFirst(4))
        guard rest.contains(".") else { return host }
        return rest
    }

    private static func normalizePath(_ path: String) -> String {
        var path = path.lowercased()
        if path == "/" { return "" }
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        return path
    }
}

enum AppPaths {
    static var supportDirectory: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BrowserPicker", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

@MainActor
final class RulesEngine: ObservableObject {
    let rulesFileURL: URL
    @Published private(set) var rules: [Rule] = []
    @Published private(set) var recents: [LaunchTargetRef] = []

    struct LaunchTargetRef: Codable, Hashable {
        let browserId: String
        let profileDirectory: String?
        var timestamp: Date
    }

    init(fileURL: URL? = nil) {
        if let fileURL {
            rulesFileURL = fileURL
        } else {
            rulesFileURL = AppPaths.supportDirectory.appendingPathComponent("rules.json")
        }
        load()
    }

    func matchingRule(for url: URL) -> Rule? {
        var best: (rule: Rule, score: Int, index: Int)?
        for (index, rule) in rules.enumerated() {
            guard rule.enabled, matches(rule, url: url) else { continue }
            let score = specificity(rule)
            if let best, (score, index) <= (best.score, best.index) { continue }
            best = (rule, score, index)
        }
        return best?.rule
    }

    func match(url: URL, in registry: BrowserRegistry) -> LaunchTarget? {
        guard let rule = matchingRule(for: url) else { return nil }
        return registry.launchTarget(browserId: rule.targetBrowserId, profileDirectory: rule.targetProfileDirectory)
    }

    @discardableResult
    func add(_ rule: Rule, replaceSamePattern: Bool = false) -> UUID {
        let stored = canonical(rule)
        var next = rules
        if replaceSamePattern {
            let pattern = stored.pattern
            next.removeAll { $0.type == stored.type && canonical($0).pattern == pattern }
        }
        next.append(stored)
        rules = next
        save()
        return stored.id
    }

    func update(_ rule: Rule) {
        guard let index = rules.firstIndex(where: { $0.id == rule.id }) else { return }
        var stored = rule
        let trimmed = stored.pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            stored.pattern = ""
        } else {
            let previous = rules[index]
            let canonicalPattern = storedPattern(type: stored.type, raw: trimmed)
            if previous.type == .domain, stored.type == .domain,
               storedPattern(type: .domain, raw: previous.pattern) != canonicalPattern {
                stored.type = .urlPattern
                stored.pattern = storedPattern(type: .urlPattern, raw: trimmed)
            } else {
                stored.pattern = canonicalPattern
            }
        }
        var next = rules
        next[index] = stored
        rules = next
        save()
    }

    func delete(id: UUID) {
        delete(ids: [id])
    }

    func delete(ids: Set<UUID>) {
        let next = rules.filter { !ids.contains($0.id) }
        guard next.count != rules.count else { return }
        rules = next
        save()
    }

    func recordRecent(target: LaunchTarget) {
        let ref = LaunchTargetRef(
            browserId: target.browser.id,
            profileDirectory: target.profile?.directory,
            timestamp: Date()
        )
        var next = recents
        next.removeAll { $0.browserId == ref.browserId && $0.profileDirectory == ref.profileDirectory }
        next.insert(ref, at: 0)
        if next.count > 8 { next = Array(next.prefix(8)) }
        recents = next
        save()
    }

    private func matches(_ rule: Rule, url: URL) -> Bool {
        guard !rule.pattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !rule.targetBrowserId.isEmpty else { return false }
        switch rule.type {
        case .urlPattern:
            return URLPatterns.matches(pattern: rule.pattern, url: url)
        case .domain:
            let host = URLPatterns.normalizePattern(rule.pattern)
            guard !host.isEmpty else { return false }
            return URLPatterns.matches(pattern: "*.\(host)", url: url)
        case .regex:
            guard let expression = try? NSRegularExpression(pattern: rule.pattern) else { return false }
            let string = url.absoluteString as NSString
            return expression.firstMatch(in: url.absoluteString, range: NSRange(location: 0, length: string.length)) != nil
        case .sourceApp:
            return false
        }
    }

    private func specificity(_ rule: Rule) -> Int {
        switch rule.type {
        case .urlPattern:
            return URLPatterns.specificity(of: rule.pattern)
        case .domain:
            return URLPatterns.specificity(of: URLPatterns.normalizePattern(rule.pattern))
        case .regex:
            return URLPatterns.regexSpecificity(rule.pattern)
        case .sourceApp:
            return 0
        }
    }

    private func canonical(_ rule: Rule) -> Rule {
        var rule = rule
        let trimmed = rule.pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        rule.pattern = trimmed.isEmpty ? "" : storedPattern(type: rule.type, raw: trimmed)
        return rule
    }

    private func storedPattern(type: RuleType, raw: String) -> String {
        switch type {
        case .urlPattern, .domain:
            return URLPatterns.normalizePattern(raw)
        case .regex, .sourceApp:
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private struct Persisted: Codable {
        var rules: [Rule]
        var recents: [LaunchTargetRef]?
    }

    private func load() {
        guard let data = try? Data(contentsOf: rulesFileURL),
              let decoded = try? JSONDecoder().decode(Persisted.self, from: data) else { return }
        rules = decoded.rules
        recents = decoded.recents ?? []
    }

    private func save() {
        let parent = rulesFileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let persisted = Persisted(rules: rules, recents: recents)
        if let data = try? JSONEncoder().encode(persisted) {
            try? data.write(to: rulesFileURL, options: .atomic)
        }
    }
}
