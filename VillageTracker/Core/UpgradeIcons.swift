import Foundation

enum UpgradeIcons {
    // Keep downloaded and built-in art on the same keys across accounts and both widgets.
    static func key(_ item: Upgrade) -> String {
        [4, 26, 28, 73].contains(item.dataID / 1_000_000) ? "\(item.dataID)" : "\(item.dataID)_\(item.targetLevel)"
    }

    private static let thumbnails: [String: Data] = {
        #if SWIFT_PACKAGE
        let directory = Bundle.module.resourceURL ?? Bundle.module.bundleURL
        #else
        // Both widgets read the single catalog in the containing app, even before first launch.
        let directory = SharedGroupPlan.applicationBundleURL(for: Bundle.main.bundleURL)
        #endif
        let url = directory.appendingPathComponent("UpgradeIcons.plist")
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let icons = try? PropertyListDecoder().decode([String: Data].self, from: data) else { return [:] }
        return icons
    }()

    static func thumbnail(for item: Upgrade) -> Data? {
        // New levels can appear in exports before their artwork becomes available.
        thumbnails[key(item)] ?? thumbnails[String(item.dataID)] ?? thumbnails["\(item.dataID)_\(item.level)"]
    }

    static func downloads(in database: Database, directory: URL, now: Date,
                          force: Bool = false, forceKeys: Set<String> = []) -> [(item: Upgrade, force: Bool)] {
        // Reserve the budget for hot updates and missing icons across all villages.
        var seen = Set<String>()
        var updated: [Upgrade] = []
        var missing: [Upgrade] = []
        var cached: [Upgrade] = []
        for account in database.orderedAccounts {
            for item in account.active(at: now) {
                let identifier = key(item)
                guard seen.insert(identifier).inserted else { continue }
                if forceKeys.contains(identifier) || forceKeys.contains(String(item.dataID)) {
                    updated.append(item)
                    continue
                }
                let file = directory.appendingPathComponent("\(identifier).png")
                if FileManager.default.fileExists(atPath: file.path) {
                    if force { cached.append(item) }
                    continue
                }
                let failure = directory.appendingPathComponent("\(identifier).failed")
                if !force, let date = try? failure.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                   now.timeIntervalSince(date) < 86400 { continue }
                missing.append(item)
            }
        }
        let requests = updated.map { ($0, true) } + (missing + cached).map { ($0, force) }
        return Array(requests.prefix(60))
    }

    static func candidates(_ item: Upgrade) -> [URL] {
        let override = GameDataOverrides.current
        let identifier = key(item)
        var customURLs = override.iconURLs(for: identifier)
        if identifier != String(item.dataID) { customURLs += override.iconURLs(for: String(item.dataID)) }
        guard let name = ItemNames.englishName(for: item.dataID) else { return customURLs }
        // The CDN retains straight apostrophes in builder's_hut and otto's_outpost.
        let slug = name.lowercased().replacingOccurrences(of: " ", with: "_").filter { !".?’".contains($0) }
        let village = [.bb, .starlab].contains(item.category) ? "builder-base" : "home-village"
        let group = item.dataID / 1_000_000
        var paths: [String]
        switch group {
        case 1, 12:
            let section = group == 1 ? "buildings" : "traps"
            let path = "\(section)/\(village)/\(slug)"
            paths = ["\(path)/level_\(item.targetLevel).webp"]
            // A failed network request must not permanently cache the previous
            // level over a bundled target-level thumbnail or a patch icon.
            if thumbnails[identifier] == nil, customURLs.isEmpty {
                paths += ["\(path)/level_\(max(1, item.level)).webp", "\(path)/icon.webp"]
            }
        case 4: paths = ["troops/\(slug)/icon.webp", "troops/\(slug).webp"]
        case 26: paths = ["spells/\(slug).webp", "spells/\(slug.replacingOccurrences(of: "_spell", with: "")).webp", "spells/\(slug)/icon.webp"]
        case 28: paths = ["heroes/\(slug)/icon.webp", "heroes/\(slug).webp"]
        case 73: paths = ["pets/\(slug)/icon.webp", "pets/\(slug).webp"]
        default: paths = ["guardians/\(slug)/icon.webp", "guardians/\(slug)/level_\(item.targetLevel).webp", "guardians/\(slug).webp"]
        }
        if slug.contains("'") {
            paths += paths.map { $0.replacingOccurrences(of: "'", with: "") }
        }
        return customURLs + paths.compactMap { URL(string: "https://assets.clashk.ing/" + $0) }
    }
}
