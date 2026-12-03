import Foundation

struct PathChoice: Hashable {
    var host: String
    var segment: String
    var targetID: String
}

enum SmartScope {
    static let builtInPathHosts: Set<String> = [
        "github.com",
        "gitlab.com",
        "bitbucket.org",
        "huggingface.co",
        "dev.azure.com",
    ]

    static let reservedGitHubSegments: Set<String> = [
        "about",
        "account",
        "apps",
        "codespaces",
        "collections",
        "contact",
        "customer-stories",
        "customers",
        "dashboard",
        "education",
        "enterprise",
        "events",
        "explore",
        "features",
        "git-guides",
        "issues",
        "join",
        "login",
        "logout",
        "marketplace",
        "new",
        "nonprofit",
        "notifications",
        "orgs",
        "organizations",
        "pricing",
        "pull",
        "pulls",
        "readme",
        "resources",
        "search",
        "security",
        "sessions",
        "settings",
        "signup",
        "site",
        "solutions",
        "sponsors",
        "starred",
        "team",
        "topics",
        "trending",
        "watching",
    ]

    static func host(of url: URL) -> String? {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        return stripWWW(host)
    }

    static func firstSegment(of url: URL) -> String? {
        url.path.split(separator: "/").first.map { $0.lowercased() }
    }

    static func scopes(for url: URL, choices: [PathChoice] = []) -> [String] {
        guard let host = host(of: url) else { return [] }
        var result: [String] = []
        let segment = firstSegment(of: url) ?? ""
        if isPathScoped(host, choices: choices), !segment.isEmpty, !isReserved(host: host, segment: segment) {
            result.append("\(host)/\(segment)/*")
        }
        result.append("\(host)/*")
        return result
    }

    static func primaryScope(for url: URL, choices: [PathChoice] = []) -> String {
        if let first = scopes(for: url, choices: choices).first { return first }
        if let host = host(of: url) { return "\(host)/*" }
        return ""
    }

    static func isPathScoped(_ host: String, choices: [PathChoice]) -> Bool {
        builtInPathHosts.contains(host) || variedHosts(in: choices).contains(host)
    }

    static func variedHosts(in choices: [PathChoice]) -> Set<String> {
        var grouped: [String: [String: Set<String>]] = [:]
        for choice in choices {
            let host = choice.host.lowercased()
            let segment = choice.segment.lowercased()
            guard !segment.isEmpty, !isReserved(host: host, segment: segment) else { continue }
            grouped[host, default: [:]][segment, default: []].insert(choice.targetID)
        }
        var hosts = Set<String>()
        for (host, segments) in grouped {
            guard segments.count >= 2 else { continue }
            let signatures = Set(segments.values.map { $0.sorted().joined(separator: "\u{1f}") })
            if signatures.count >= 2 {
                hosts.insert(host)
            }
        }
        return hosts
    }

    static func isReserved(host: String, segment: String) -> Bool {
        host == "github.com" && reservedGitHubSegments.contains(segment.lowercased())
    }

    private static func stripWWW(_ host: String) -> String {
        guard host.hasPrefix("www.") else { return host }
        let rest = String(host.dropFirst(4))
        guard rest.contains(".") else { return host }
        return rest
    }
}
