import Combine
import Foundation

enum HistoryVia: String, Codable, Hashable {
    case picker
    case rule
    case learned
}

struct HistoryEntry: Codable, Identifiable, Hashable {
    var id: UUID
    var url: String
    var scope: String
    var browserId: String
    var profileDirectory: String?
    var date: Date
    var via: HistoryVia
}

struct LearnedRoute: Identifiable, Hashable {
    var scope: String
    var browserId: String
    var profileDirectory: String?
    var count: Int
    var id: String { scope }
}

struct UsualTarget: Hashable {
    var browserId: String
    var profileDirectory: String?
}

@MainActor
final class HistoryStore: ObservableObject {
    static let cap = 2000

    let fileURL: URL
    private let defaults: UserDefaults

    @Published private(set) var entries: [HistoryEntry] = []
    @Published private(set) var forgottenScopes: Set<String> = []

    @Published var saveHistory: Bool {
        didSet { defaults.set(saveHistory, forKey: Key.saveHistory) }
    }

    @Published var learnFromHistory: Bool {
        didSet { defaults.set(learnFromHistory, forKey: Key.learnFromHistory) }
    }

    @Published var learnThreshold: Int {
        didSet {
            let clamped = min(5, max(2, learnThreshold))
            if learnThreshold != clamped {
                learnThreshold = clamped
                return
            }
            defaults.set(clamped, forKey: Key.learnThreshold)
        }
    }

    init(fileURL: URL? = nil, defaults: UserDefaults = .standard) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            self.fileURL = AppPaths.supportDirectory.appendingPathComponent("history.json")
        }
        self.defaults = defaults
        saveHistory = defaults.object(forKey: Key.saveHistory) as? Bool ?? true
        learnFromHistory = defaults.object(forKey: Key.learnFromHistory) as? Bool ?? true
        let storedThreshold = defaults.object(forKey: Key.learnThreshold) as? Int ?? 3
        learnThreshold = min(5, max(2, storedThreshold))
        load()
    }

    func record(url: URL, browserId: String, profileDirectory: String?, via: HistoryVia) {
        var choices = pathChoices()
        if via == .picker, let host = SmartScope.host(of: url), let segment = SmartScope.firstSegment(of: url) {
            choices.append(PathChoice(host: host, segment: segment, targetID: Self.targetID(browserId, profileDirectory)))
        }
        let scope = SmartScope.primaryScope(for: url, choices: choices)
        var forgot = forgottenScopes
        let clearedForget = via == .picker && forgot.remove(scope) != nil
        if clearedForget { forgottenScopes = forgot }

        guard saveHistory else {
            if clearedForget { save() }
            return
        }

        let entry = HistoryEntry(
            id: UUID(),
            url: url.absoluteString,
            scope: scope,
            browserId: browserId,
            profileDirectory: profileDirectory,
            date: Date(),
            via: via
        )
        var next = entries
        next.insert(entry, at: 0)
        if next.count > Self.cap { next = Array(next.prefix(Self.cap)) }
        entries = next
        save()
    }

    func learnedChoice(for url: URL) -> UsualTarget? {
        guard learnFromHistory else { return nil }
        let scope = SmartScope.primaryScope(for: url, choices: pathChoices())
        guard !scope.isEmpty, !forgottenScopes.contains(scope) else { return nil }
        let picks = entries.filter { $0.via == .picker && $0.scope == scope }
        let count = min(5, max(2, learnThreshold))
        guard picks.count >= count else { return nil }
        let recent = picks.prefix(count)
        guard let first = recent.first else { return nil }
        let same = recent.allSatisfy {
            $0.browserId == first.browserId && $0.profileDirectory == first.profileDirectory
        }
        guard same else { return nil }
        return UsualTarget(browserId: first.browserId, profileDirectory: first.profileDirectory)
    }

    func learnedLaunchTarget(for url: URL, registry: BrowserRegistry) -> LaunchTarget? {
        guard let choice = learnedChoice(for: url) else { return nil }
        return registry.launchTarget(browserId: choice.browserId, profileDirectory: choice.profileDirectory)
    }

    func learnedRoutes() -> [LearnedRoute] {
        guard learnFromHistory else { return [] }
        var order: [String] = []
        var grouped: [String: [HistoryEntry]] = [:]
        for entry in entries where entry.via == .picker {
            if grouped[entry.scope] == nil { order.append(entry.scope) }
            grouped[entry.scope, default: []].append(entry)
        }
        let count = min(5, max(2, learnThreshold))
        var routes: [LearnedRoute] = []
        for scope in order {
            guard !forgottenScopes.contains(scope), let picks = grouped[scope], picks.count >= count else { continue }
            let sample = picks[0]
            let recent = picks.prefix(count)
            guard recent.allSatisfy({ $0.browserId == sample.browserId && $0.profileDirectory == sample.profileDirectory }) else { continue }
            var streak = 0
            for entry in picks {
                if entry.browserId == sample.browserId && entry.profileDirectory == sample.profileDirectory {
                    streak += 1
                } else {
                    break
                }
            }
            routes.append(LearnedRoute(
                scope: scope,
                browserId: sample.browserId,
                profileDirectory: sample.profileDirectory,
                count: streak
            ))
        }
        return routes
    }

    func usualTarget(for scope: String) -> UsualTarget? {
        let picks = entries.filter { $0.via == .picker && $0.scope == scope }
        var counts: [String: Int] = [:]
        var sample: [String: HistoryEntry] = [:]
        for entry in picks {
            let key = Self.targetID(entry.browserId, entry.profileDirectory)
            counts[key, default: 0] += 1
            if sample[key] == nil { sample[key] = entry }
        }
        let ranked = counts.sorted { $0.value > $1.value }
        guard let best = ranked.first, best.value >= 2 else { return nil }
        if ranked.count > 1, ranked[1].value == best.value { return nil }
        guard let entry = sample[best.key] else { return nil }
        return UsualTarget(browserId: entry.browserId, profileDirectory: entry.profileDirectory)
    }

    func forget(scope: String) {
        var next = forgottenScopes
        next.insert(scope)
        forgottenScopes = next
        save()
    }

    func delete(id: UUID) {
        let next = entries.filter { $0.id != id }
        guard next.count != entries.count else { return }
        entries = next
        save()
    }

    func clear() {
        guard !entries.isEmpty else { return }
        entries = []
        save()
    }

    func pathChoices() -> [PathChoice] {
        entries.compactMap { entry in
            guard entry.via == .picker, let url = URL(string: entry.url) else { return nil }
            guard let host = SmartScope.host(of: url), let segment = SmartScope.firstSegment(of: url) else { return nil }
            return PathChoice(host: host, segment: segment, targetID: Self.targetID(entry.browserId, entry.profileDirectory))
        }
    }

    private static func targetID(_ browserId: String, _ profileDirectory: String?) -> String {
        if let profileDirectory { return "\(browserId)\n\(profileDirectory)" }
        return browserId
    }

    private struct Payload: Codable {
        var entries: [HistoryEntry]
        var forgottenScopes: [String]
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let payload = try? JSONDecoder().decode(Payload.self, from: data) else { return }
        entries = payload.entries
        forgottenScopes = Set(payload.forgottenScopes)
    }

    private func save() {
        let parent = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let payload = Payload(entries: entries, forgottenScopes: forgottenScopes.sorted())
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private enum Key {
        static let saveHistory = "saveHistory"
        static let learnFromHistory = "learnFromHistory"
        static let learnThreshold = "learnThreshold"
    }
}
