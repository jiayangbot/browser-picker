import AppKit
import Foundation

struct Browser: Identifiable, Hashable {
    let id: String
    let name: String
    let bundleURL: URL
    let family: BrowserFamily
    let icon: NSImage?

    var supportsProfiles: Bool { family.supportsProfiles }
}

enum BrowserFamily: Hashable {
    case chromium(vendor: ChromiumVendor)
    case safari
    case firefox
    case unknown

    var supportsProfiles: Bool {
        if case .chromium = self { return true }
        return false
    }
}

enum ChromiumVendor: String, Hashable {
    case chrome, chromeBeta, chromeCanary, brave, edge, vivaldi, arc, opera

    var supportDirectory: String {
        switch self {
        case .chrome:       return "Google/Chrome"
        case .chromeBeta:   return "Google/Chrome Beta"
        case .chromeCanary: return "Google/Chrome Canary"
        case .brave:        return "BraveSoftware/Brave-Browser"
        case .edge:         return "Microsoft Edge"
        case .vivaldi:      return "Vivaldi"
        case .arc:          return "Arc/User Data"
        case .opera:        return "com.operasoftware.Opera"
        }
    }
}

struct Profile: Identifiable, Hashable {
    var id: String { "\(browserId)#\(directory)" }
    let browserId: String
    let directory: String
    var displayName: String
    let avatarPath: String?
    let lastUsed: Date?
}

struct LaunchTarget: Hashable, Identifiable {
    var id: String {
        if let profile { return profile.id }
        return browser.id
    }
    let browser: Browser
    let profile: Profile?

    var displayName: String {
        if let profile { return "\(browser.name) — \(profile.displayName)" }
        return browser.name
    }
}
