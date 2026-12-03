import Foundation
import Testing
@testable import BrowserPicker

struct PatternTests {
    @Test func githubOwnerMatchesNestedPath() {
        let url = URL(string: "https://github.com/acme/repo/pull/1")!
        #expect(URLPatterns.matches(pattern: "github.com/acme/*", url: url))
        #expect(URLPatterns.normalizeURL(url) == "github.com/acme/repo/pull/1")
    }

    @Test func patternIgnoresSchemeWwwQueryAndFragment() {
        let url = URL(string: "https://www.GitHub.com/Acme/repo/pull/1?diff=1#files")!
        #expect(URLPatterns.matches(pattern: "HTTPS://GitHub.com/Acme/*", url: url))
        #expect(URLPatterns.matches(pattern: "github.com/acme", url: URL(string: "https://github.com/acme")!))
        #expect(!URLPatterns.matches(pattern: "github.com/acme", url: URL(string: "https://github.com/acme/repo")!))
        #expect(!URLPatterns.matches(pattern: "github.com/acme/*", url: URL(string: "https://github.com/acme-other")!))
        #expect(!URLPatterns.matches(pattern: "github.com/acme/*", url: URL(string: "https://github.com/other/acme")!))
    }

    @Test func atlassianHostMatchesAnyPath() {
        #expect(URLPatterns.matches(
            pattern: "acme.atlassian.net/*",
            url: URL(string: "https://acme.atlassian.net/browse/X-1?x=1#frag")!
        ))
        #expect(URLPatterns.matches(
            pattern: "acme.atlassian.net/*",
            url: URL(string: "https://acme.atlassian.net")!
        ))
        #expect(URLPatterns.matches(
            pattern: "acme.atlassian.net/*",
            url: URL(string: "https://acme.atlassian.net/")!
        ))
        #expect(!URLPatterns.matches(
            pattern: "acme.atlassian.net/*",
            url: URL(string: "https://other.atlassian.net/browse/X-1")!
        ))
    }

    @Test func starHostMatchesSubdomainsAndApex() {
        #expect(URLPatterns.matches(pattern: "*.example.com", url: URL(string: "https://example.com/a")!))
        #expect(URLPatterns.matches(pattern: "*.example.com", url: URL(string: "https://a.example.com/a")!))
        #expect(URLPatterns.matches(pattern: "*.example.com", url: URL(string: "https://a.b.example.com")!))
        #expect(!URLPatterns.matches(pattern: "*.example.com", url: URL(string: "https://example.com.evil/a")!))
        #expect(!URLPatterns.matches(pattern: "*.example.com", url: URL(string: "https://notexample.com")!))
        #expect(URLPatterns.matches(pattern: "example.com", url: URL(string: "https://example.com/a")!))
        #expect(!URLPatterns.matches(pattern: "example.com", url: URL(string: "https://a.example.com/a")!))
    }

    @Test func specificityCountsLiteralCharacters() {
        #expect(URLPatterns.specificity(of: "github.com/*") < URLPatterns.specificity(of: "github.com/acme/*"))
        #expect(URLPatterns.specificity(of: "github.com/acme/*") < URLPatterns.specificity(of: "github.com/acme/repo/*"))
        #expect(URLPatterns.specificity(of: "*.example.com") == ".example.com".count)
    }
}

struct SmartScopeTests {
    @Test func githubOwnerAndHost() {
        let url = URL(string: "https://github.com/acme/repo/issues/3")!
        #expect(SmartScope.scopes(for: url) == ["github.com/acme/*", "github.com/*"])
        #expect(SmartScope.primaryScope(for: url) == "github.com/acme/*")
        #expect(SmartScope.scopes(for: URL(string: "https://www.GitHub.com/Acme/repo")!) == ["github.com/acme/*", "github.com/*"])
        #expect(SmartScope.scopes(for: URL(string: "https://github.com")!) == ["github.com/*"])
        #expect(SmartScope.scopes(for: URL(string: "https://gitlab.com/acme/group")!) == ["gitlab.com/acme/*", "gitlab.com/*"])
        #expect(SmartScope.scopes(for: URL(string: "https://dev.azure.com/acme/project/_workitems")!) == ["dev.azure.com/acme/*", "dev.azure.com/*"])
    }

    @Test func atlassianIsHostOnly() {
        let url = URL(string: "https://acme.atlassian.net/browse/X-1")!
        #expect(SmartScope.scopes(for: url) == ["acme.atlassian.net/*"])
        #expect(SmartScope.primaryScope(for: url) == "acme.atlassian.net/*")
    }

    @Test func reservedGitHubSegmentsStayOnTheHost() {
        for path in ["settings/profile", "notifications", "login", "orgs/acme", "marketplace/foo"] {
            let url = URL(string: "https://github.com/\(path)")!
            #expect(SmartScope.scopes(for: url) == ["github.com/*"])
        }
        let choices = [
            PathChoice(host: "github.com", segment: "settings", targetID: "a"),
            PathChoice(host: "github.com", segment: "acme", targetID: "b"),
        ]
        #expect(SmartScope.scopes(for: URL(string: "https://github.com/settings/x")!, choices: choices) == ["github.com/*"])
        #expect(SmartScope.scopes(for: URL(string: "https://github.com/acme/repo")!, choices: choices) == ["github.com/acme/*", "github.com/*"])
    }

    @Test func historySplitsHostsWhenPathTargetsDiffer() {
        let same = [
            PathChoice(host: "notes.example", segment: "alpha", targetID: "chrome"),
            PathChoice(host: "notes.example", segment: "beta", targetID: "chrome"),
        ]
        #expect(SmartScope.scopes(for: URL(string: "https://notes.example/alpha/1")!, choices: same) == ["notes.example/*"])

        let different = [
            PathChoice(host: "notes.example", segment: "alpha", targetID: "chrome"),
            PathChoice(host: "notes.example", segment: "beta", targetID: "safari"),
        ]
        #expect(SmartScope.scopes(for: URL(string: "https://notes.example/alpha/1")!, choices: different) == ["notes.example/alpha/*", "notes.example/*"])
        #expect(SmartScope.scopes(for: URL(string: "https://notes.example/settings/x")!, choices: [
            PathChoice(host: "notes.example", segment: "settings", targetID: "a"),
            PathChoice(host: "notes.example", segment: "acme", targetID: "b"),
        ]) == ["notes.example/settings/*", "notes.example/*"])
    }
}

@MainActor
struct RulesEngineTests {
    @Test func legacyDomainDecodesAndMatchesSubdomains() throws {
        let harness = try FileHarness(name: "rules.json")
        defer { harness.cleanup() }
        let id = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let json = """
        {"rules":[{"id":"\(id.uuidString)","type":"domain","pattern":"Example.COM","targetBrowserId":"com.apple.Safari"}],"recents":[]}
        """
        try json.write(to: harness.file, atomically: true, encoding: .utf8)
        let engine = RulesEngine(fileURL: harness.file)
        #expect(engine.rules.count == 1)
        #expect(engine.rules[0].enabled)
        #expect(engine.rules[0].type == .domain)
        #expect(engine.rules[0].pattern == "Example.COM")
        #expect(engine.rulesFileURL == harness.file)
        #expect(!engine.rulesFileURL.path.contains("Application Support"))

        let hit = engine.matchingRule(for: URL(string: "https://foo.example.com/browse/X-1")!)
        #expect(hit?.id == id)
        #expect(engine.matchingRule(for: URL(string: "https://www.example.com/a")!)?.id == id)
        #expect(engine.matchingRule(for: URL(string: "https://notexample.com/")!) == nil)
    }

    @Test func missingEnabledDecodesAsTrueAndFalseStaysOff() throws {
        let harness = try FileHarness(name: "rules.json")
        defer { harness.cleanup() }
        let json = """
        {"rules":[
          {"type":"domain","pattern":"example.com","targetBrowserId":"com.apple.Safari"},
          {"type":"urlPattern","pattern":"example.org/*","targetBrowserId":"org.example","enabled":false}
        ],"recents":[]}
        """
        try json.write(to: harness.file, atomically: true, encoding: .utf8)
        let engine = RulesEngine(fileURL: harness.file)
        #expect(engine.rules.count == 2)
        #expect(engine.rules[0].enabled)
        #expect(!engine.rules[1].enabled)
        #expect(engine.matchingRule(for: URL(string: "https://example.org/a")!) == nil)
    }

    @Test func mostSpecificEnabledRuleWins() throws {
        let harness = try FileHarness(name: "rules.json")
        defer { harness.cleanup() }
        let engine = RulesEngine(fileURL: harness.file)
        engine.add(Rule(type: .domain, pattern: "github.com", targetBrowserId: "domain"))
        engine.add(Rule(type: .urlPattern, pattern: "github.com/*", targetBrowserId: "host", enabled: true))
        engine.add(Rule(type: .urlPattern, pattern: "github.com/acme/*", targetBrowserId: "owner", enabled: true))
        engine.add(Rule(type: .urlPattern, pattern: "github.com/acme/repo/*", targetBrowserId: "repo", enabled: false))
        engine.add(Rule(type: .regex, pattern: "atlassian", targetBrowserId: "regex", enabled: true))
        engine.add(Rule(type: .urlPattern, pattern: "acme.atlassian.net/*", targetBrowserId: "jira", enabled: true))

        let pull = URL(string: "https://www.GitHub.com/Acme/repo/pull/1?x=1#y")!
        #expect(engine.matchingRule(for: pull)?.targetBrowserId == "owner")
        #expect(engine.matchingRule(for: URL(string: "https://github.com/other")!)?.targetBrowserId == "host")

        let jira = URL(string: "https://acme.atlassian.net/browse/X-1")!
        #expect(engine.matchingRule(for: jira)?.targetBrowserId == "jira")
    }

    @Test func equalSpecificityUsesTheLaterRule() throws {
        let harness = try FileHarness(name: "rules.json")
        defer { harness.cleanup() }
        let engine = RulesEngine(fileURL: harness.file)
        engine.add(Rule(type: .urlPattern, pattern: "example.com/abc/*", targetBrowserId: "first"))
        engine.add(Rule(type: .urlPattern, pattern: "*.example.com/abc", targetBrowserId: "second"))
        #expect(URLPatterns.specificity(of: "example.com/abc/*") == URLPatterns.specificity(of: "*.example.com/abc"))
        #expect(engine.matchingRule(for: URL(string: "https://example.com/abc")!)?.targetBrowserId == "second")
    }

    @Test func regexStillMatchesAbsoluteString() throws {
        let harness = try FileHarness(name: "rules.json")
        defer { harness.cleanup() }
        let engine = RulesEngine(fileURL: harness.file)
        engine.add(Rule(type: .regex, pattern: "example\\.org/only.*", targetBrowserId: "regex"))
        #expect(engine.matchingRule(for: URL(string: "https://example.org/only/path")!)?.targetBrowserId == "regex")
        #expect(engine.matchingRule(for: URL(string: "https://example.com/only/path")!) == nil)
    }

    @Test func replaceURLPatternKeepsOneRule() throws {
        let harness = try FileHarness(name: "rules.json")
        defer { harness.cleanup() }
        let engine = RulesEngine(fileURL: harness.file)
        engine.add(Rule(type: .urlPattern, pattern: "https://github.com/acme/*", targetBrowserId: "old"), replaceSamePattern: true)
        engine.add(Rule(type: .urlPattern, pattern: "github.com/acme/*", targetBrowserId: "new", targetProfileDirectory: "Work"), replaceSamePattern: true)
        #expect(engine.rules.count == 1)
        #expect(engine.rules[0].pattern == "github.com/acme/*")
        #expect(engine.rules[0].targetBrowserId == "new")
        #expect(engine.rules[0].targetProfileDirectory == "Work")

        let reloaded = RulesEngine(fileURL: harness.file)
        #expect(reloaded.rules.count == 1)
        #expect(reloaded.rules[0].enabled)
        #expect(reloaded.rules[0].targetProfileDirectory == "Work")
    }
}

@MainActor
struct HistoryLearnTests {
    @Test func defaultsAndThresholdClamp() throws {
        let harness = try HistoryHarness()
        defer { harness.cleanup() }
        #expect(harness.store.saveHistory)
        #expect(harness.store.learnFromHistory)
        #expect(harness.store.learnThreshold == 3)
        #expect(!harness.store.fileURL.path.contains("Application Support"))

        harness.store.learnThreshold = 1
        #expect(harness.store.learnThreshold == 2)
        harness.store.learnThreshold = 9
        #expect(harness.store.learnThreshold == 5)
        harness.store.learnThreshold = 4
        harness.store.saveHistory = false
        harness.store.learnFromHistory = false

        let again = HistoryStore(fileURL: harness.store.fileURL, defaults: harness.defaults)
        #expect(again.learnThreshold == 4)
        #expect(!again.saveHistory)
        #expect(!again.learnFromHistory)
    }

    @Test func learnsAfterThresholdOfPickerChoices() throws {
        let harness = try HistoryHarness()
        defer { harness.cleanup() }
        let url = URL(string: "https://acme.atlassian.net/browse/X-1")!
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        #expect(harness.store.learnedChoice(for: url) == nil)

        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: "Work", via: .rule)
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: "Work", via: .learned)
        #expect(harness.store.learnedChoice(for: url) == nil)

        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: "Work", via: .picker)
        #expect(harness.store.learnedChoice(for: url) == nil)

        harness.store.record(url: url, browserId: "com.google.Chrome", profileDirectory: "Work", via: .picker)
        harness.store.record(url: url, browserId: "com.google.Chrome", profileDirectory: "Work", via: .picker)
        harness.store.record(url: url, browserId: "com.google.Chrome", profileDirectory: "Work", via: .picker)
        #expect(harness.store.learnedChoice(for: url) == UsualTarget(browserId: "com.google.Chrome", profileDirectory: "Work"))
        #expect(harness.store.entries.first?.via == .picker)

        let routes = harness.store.learnedRoutes()
        #expect(routes.count == 1)
        #expect(routes[0].scope == "acme.atlassian.net/*")
        #expect(routes[0].count == 3)
        #expect(routes[0].profileDirectory == "Work")
    }

    @Test func thresholdSettingChangesHowManyChoicesAreRequired() throws {
        let harness = try HistoryHarness()
        defer { harness.cleanup() }
        harness.store.learnThreshold = 2
        let url = URL(string: "https://github.com/acme/repo/issues/3")!
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        #expect(harness.store.learnedChoice(for: url) == nil)
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        #expect(harness.store.learnedChoice(for: url)?.browserId == "com.apple.Safari")
        #expect(harness.store.entries.allSatisfy { $0.scope == "github.com/acme/*" })
    }

    @Test func mixedTargetsAndProfilesDoNotLearn() throws {
        let harness = try HistoryHarness()
        defer { harness.cleanup() }
        let url = URL(string: "https://acme.atlassian.net/browse/X-1")!
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: "Work", via: .picker)
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: "Personal", via: .picker)
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: "Work", via: .picker)
        #expect(harness.store.learnedChoice(for: url) == nil)
        #expect(harness.store.learnedRoutes().isEmpty)
    }

    @Test func forgetStopsLearningUntilTheNextPickerChoice() throws {
        let harness = try HistoryHarness()
        defer { harness.cleanup() }
        let url = URL(string: "https://acme.atlassian.net/browse/X-1")!
        let scope = "acme.atlassian.net/*"
        for _ in 0..<3 {
            harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        }
        #expect(harness.store.learnedChoice(for: url) != nil)
        harness.store.forget(scope: scope)
        #expect(harness.store.learnedChoice(for: url) == nil)
        #expect(harness.store.learnedRoutes().isEmpty)

        harness.store.saveHistory = false
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        #expect(harness.store.entries.count == 3)
        #expect(harness.store.learnedChoice(for: url) != nil)
    }

    @Test func saveHistoryOffSkipsNewEntriesAndCapKeepsNewest() throws {
        let harness = try HistoryHarness()
        defer { harness.cleanup() }
        let url = URL(string: "https://example.com/start")!
        harness.store.saveHistory = false
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        #expect(harness.store.entries.isEmpty)

        harness.store.saveHistory = true
        for index in 0...HistoryStore.cap {
            let item = URL(string: "https://example.com/\(index)")!
            harness.store.record(url: item, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        }
        #expect(harness.store.entries.count == HistoryStore.cap)
        #expect(harness.store.entries.first?.url == "https://example.com/\(HistoryStore.cap)")
    }

    @Test func usualTargetNeedsAStrictLead() throws {
        let harness = try HistoryHarness()
        defer { harness.cleanup() }
        let url = URL(string: "https://acme.atlassian.net/browse/X-1")!
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        #expect(harness.store.usualTarget(for: "acme.atlassian.net/*") == nil)
        harness.store.record(url: url, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        #expect(harness.store.usualTarget(for: "acme.atlassian.net/*")?.browserId == "com.apple.Safari")
        harness.store.record(url: url, browserId: "com.google.Chrome", profileDirectory: "Work", via: .picker)
        harness.store.record(url: url, browserId: "com.google.Chrome", profileDirectory: "Work", via: .picker)
        #expect(harness.store.usualTarget(for: "acme.atlassian.net/*") == nil)
    }

    @Test func smartPathScopesAreRecordedFromPickerChoices() throws {
        let harness = try HistoryHarness()
        defer { harness.cleanup() }
        let alpha = URL(string: "https://notes.example/alpha/item")!
        let beta = URL(string: "https://notes.example/beta/item")!
        harness.store.record(url: alpha, browserId: "com.apple.Safari", profileDirectory: nil, via: .picker)
        #expect(harness.store.entries[0].scope == "notes.example/*")
        harness.store.record(url: beta, browserId: "com.google.Chrome", profileDirectory: "Work", via: .picker)
        #expect(harness.store.entries[0].scope == "notes.example/beta/*")
        #expect(SmartScope.scopes(for: alpha, choices: harness.store.pathChoices()) == ["notes.example/alpha/*", "notes.example/*"])
    }
}

private struct FileHarness {
    let directory: URL
    let file: URL

    init(name: String) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserPickerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent(name)
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: directory)
    }
}

@MainActor
private final class HistoryHarness {
    let directory: URL
    let suite: String
    let defaults: UserDefaults
    let store: HistoryStore

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BrowserPickerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        suite = "BrowserPickerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        store = HistoryStore(fileURL: directory.appendingPathComponent("history.json"), defaults: defaults)
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: directory)
        defaults.removePersistentDomain(forName: suite)
    }
}
