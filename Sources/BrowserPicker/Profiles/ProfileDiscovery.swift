import Foundation

enum ChromiumLocalState {
    static func localStateURL(inUserDataRoot root: URL) -> URL {
        root.appendingPathComponent("Local State")
    }

    private static func json(inUserDataRoot root: URL) -> [String: Any]? {
        guard
            let data = try? Data(contentsOf: localStateURL(inUserDataRoot: root)),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return json
    }

    static func openProfileDirectories(inUserDataRoot root: URL) -> [String] {
        guard
            let profile = json(inUserDataRoot: root)?["profile"] as? [String: Any],
            let active = profile["last_active_profiles"] as? [String]
        else { return [] }
        return active
    }

    static func profiles(inUserDataRoot root: URL, browserId: String) -> [Profile] {
        guard
            let profileSection = json(inUserDataRoot: root)?["profile"] as? [String: Any],
            let infoCache = profileSection["info_cache"] as? [String: Any]
        else { return [] }

        return infoCache.compactMap { directory, raw in
            guard let dict = raw as? [String: Any] else { return nil }
            let name = (dict["name"] as? String)
                ?? (dict["gaia_given_name"] as? String)
                ?? directory
            let lastUsed = (dict["active_time"] as? Double).map { Date(timeIntervalSince1970: $0) }
            return Profile(
                browserId: browserId,
                directory: directory,
                displayName: name,
                avatarPath: dict["last_downloaded_gaia_picture_url_with_size"] as? String,
                lastUsed: lastUsed
            )
        }
    }
}

enum ProfileDiscovery {
    /// macOS can block reading another app's data dir until Browser Picker has Full Disk Access.
    static func isLocked(_ browser: Browser) -> Bool {
        guard case .chromium(let vendor) = browser.family else { return false }
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent(vendor.supportDirectory, isDirectory: true)
        return FileManager.default.fileExists(atPath: root.path)
            && (try? FileManager.default.contentsOfDirectory(atPath: root.path)) == nil
    }

    static func profiles(for browser: Browser) -> [Profile] {
        guard case .chromium(let vendor) = browser.family else { return [] }
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            .appendingPathComponent(vendor.supportDirectory, isDirectory: true)
        return ChromiumLocalState.profiles(inUserDataRoot: root, browserId: browser.id)
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }
}
