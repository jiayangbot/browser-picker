import AppKit
import Combine
import Foundation

private struct KnownBrowser {
    let bundleId: String
    let displayName: String
    let family: BrowserFamily
}

private let knownBrowsers: [KnownBrowser] = [
    .init(bundleId: "com.apple.Safari",                displayName: "Safari",         family: .safari),
    .init(bundleId: "com.google.Chrome",               displayName: "Google Chrome",  family: .chromium(vendor: .chrome)),
    .init(bundleId: "com.google.Chrome.beta",          displayName: "Chrome Beta",    family: .chromium(vendor: .chromeBeta)),
    .init(bundleId: "com.google.Chrome.canary",        displayName: "Chrome Canary",  family: .chromium(vendor: .chromeCanary)),
    .init(bundleId: "com.brave.Browser",               displayName: "Brave Browser",  family: .chromium(vendor: .brave)),
    .init(bundleId: "com.microsoft.edgemac",           displayName: "Microsoft Edge", family: .chromium(vendor: .edge)),
    .init(bundleId: "com.vivaldi.Vivaldi",             displayName: "Vivaldi",        family: .chromium(vendor: .vivaldi)),
    .init(bundleId: "company.thebrowser.Browser",      displayName: "Arc",            family: .chromium(vendor: .arc)),
    .init(bundleId: "com.operasoftware.Opera",         displayName: "Opera",          family: .chromium(vendor: .opera)),
    .init(bundleId: "org.mozilla.firefox",             displayName: "Firefox",        family: .firefox),
    .init(bundleId: "com.kagi.kagimacOS",              displayName: "Orion",          family: .unknown),
    .init(bundleId: "com.kagimacOS.Orion",             displayName: "Orion",          family: .unknown),
]

private struct HiddenConfig: Codable {
    var hiddenBrowserIds: [String] = []
}

private func hiddenBrowserIds() -> Set<String> {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("BrowserPicker", isDirectory: true)
    let url = support.appendingPathComponent("hidden.json")
    guard let data = try? Data(contentsOf: url),
          let config = try? JSONDecoder().decode(HiddenConfig.self, from: data) else {
        return []
    }
    return Set(config.hiddenBrowserIds)
}

final class BrowserRegistry: ObservableObject {
    @Published private(set) var browsers: [Browser] = []
    @Published private(set) var profilesByBrowser: [String: [Profile]] = [:]
    @Published private(set) var lockedBrowserNames: [String] = []

    func refresh() {
        let workspace = NSWorkspace.shared
        let hidden = hiddenBrowserIds()
        var found: [Browser] = []
        for known in knownBrowsers {
            guard !hidden.contains(known.bundleId) else { continue }
            guard let url = workspace.urlForApplication(withBundleIdentifier: known.bundleId) else { continue }
            let icon = workspace.icon(forFile: url.path)
            found.append(Browser(
                id: known.bundleId,
                name: known.displayName,
                bundleURL: url,
                family: known.family,
                icon: icon
            ))
        }
        browsers = found.sorted { lhs, rhs in
            if lhs.id == "com.google.Chrome" { return true }
            if rhs.id == "com.google.Chrome" { return false }
            if lhs.id == "com.apple.Safari" { return true }
            if rhs.id == "com.apple.Safari" { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        profilesByBrowser = [:]
        for b in browsers {
            profilesByBrowser[b.id] = ProfileDiscovery.profiles(for: b)
        }
        lockedBrowserNames = browsers.filter(ProfileDiscovery.isLocked).map(\.name)
    }

    func launchTargets() -> [LaunchTarget] {
        var result: [LaunchTarget] = []
        for b in browsers {
            let profiles = profilesByBrowser[b.id] ?? []
            if profiles.isEmpty {
                result.append(LaunchTarget(browser: b, profile: nil))
            } else {
                for p in profiles {
                    result.append(LaunchTarget(browser: b, profile: p))
                }
            }
        }
        return result
    }

    func browser(id: String) -> Browser? { browsers.first { $0.id == id } }

    func launchTarget(browserId: String, profileDirectory: String?) -> LaunchTarget? {
        guard let browser = browser(id: browserId) else { return nil }
        let profile = profileDirectory.flatMap { directory in
            (profilesByBrowser[browserId] ?? []).first { $0.directory == directory }
        }
        return LaunchTarget(browser: browser, profile: profile)
    }

    func targetName(browserId: String, profileDirectory: String?) -> String {
        guard let browser = browser(id: browserId) else {
            if let profileDirectory { return "\(browserId) — \(profileDirectory)" }
            return browserId
        }
        guard let profileDirectory else { return browser.name }
        if let profile = (profilesByBrowser[browserId] ?? []).first(where: { $0.directory == profileDirectory }) {
            return "\(browser.name) — \(profile.displayName)"
        }
        return "\(browser.name) — \(profileDirectory)"
    }
}
