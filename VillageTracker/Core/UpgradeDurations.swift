import Foundation

enum UpgradeDurations {
    typealias Table = [String: [String: Double]]
    static let cacheFileName = "durations.json"

    // Target-level seconds collected from ClashKing static_data.json with collect(_:depth:into:).
    static let bundled: Table = {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "UpgradeDurations", withExtension: "json") else { return [:] }
        return read(from: url)
    }()

    static func read(from url: URL) -> Table {
        guard let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode(Table.self, from: data) else { return [:] }
        return table
    }

    // Builder Base 2.0 troops and Battle Copter unlock at level > 1 in game exports,
    // while ClashKing static_data.json indexes their `levels` array starting at 1.
    private static let builderBaseLevelOffset: [Int: Int] = [
        4000033: 2,  // Beta Minion (unlocks Lv.3)
        4000034: 2,  // Boxer Giant (unlocks Lv.3)
        4000035: 4,  // Bomber (unlocks Lv.5)
        4000036: 12, // Power P.E.K.K.A (unlocks Lv.13)
        4000037: 6,  // Cannon Cart (unlocks Lv.7)
        4000038: 10, // Drop Ship (unlocks Lv.11)
        4000041: 4,  // Baby Dragon (BB, unlocks Lv.5)
        4000042: 8,  // Night Witch (unlocks Lv.9)
        4000070: 14, // Hog Glider (unlocks Lv.15)
        4000106: 16, // Electrofire Wizard (unlocks Lv.17)
        28000005: 14 // Battle Copter (unlocks Lv.15)
    ]

    static func collect(_ object: Any, depth: Int = 0, into result: inout Table) {
        guard depth <= 7 else { return }
        if let array = object as? [Any] {
            array.forEach { collect($0, depth: depth + 1, into: &result) }
            return
        }
        guard let node = object as? [String: Any] else { return }
        let id = ExportParser.int(node["_id"] ?? node["id"])
        if id > 999999, let levels = node["levels"] as? [[String: Any]] {
            let bbOffset = builderBaseLevelOffset[id] ?? 0
            for (index, level) in levels.enumerated() {
                let baseLevel = ExportParser.int(level["level"] ?? level["lvl"] ?? index + 1)
                let buildTime = ExportParser.number(level["build_time"])
                let upgradeTime = ["upgrade_time", "research_time"].compactMap { level[$0] }.map(ExportParser.number).first { $0 > 0 }
                if buildTime > 0 {
                    result[String(id), default: [:]][String(baseLevel)] = buildTime
                } else if let upgradeTime {
                    // ClashKing stores upgrade_time on the source level (level -> level + 1).
                    result[String(id), default: [:]][String(baseLevel + bbOffset + 1)] = upgradeTime
                }
            }
        }
        for value in node.values where value is [Any] || value is [String: Any] {
            collect(value, depth: depth + 1, into: &result)
        }
    }

    // An export only supplies remaining work. Resolve it before publishing the
    // first snapshot, including snapshots left by an interrupted earlier import.
    static func fillEstimates(in database: inout Database, directory: URL, overrides: Table) {
        let accounts = database.accounts.filter { $0.value.upgrades.contains(where: \.durationEstimated) }
        guard !accounts.isEmpty else { return }
        let cached = read(from: directory.appendingPathComponent(cacheFileName))
        let catalog = merge(base: bundled, override: cached)
        let table = merge(base: catalog, override: overrides)
        for (tag, var account) in accounts {
            for index in account.upgrades.indices where account.upgrades[index].durationEstimated {
                apply(table, to: &account.upgrades[index], preserveUnlisted: true)
            }
            database.accounts[tag] = account
        }
    }

    static func apply(_ table: Table, to account: inout Account, preserveUnlisted: Bool = false) {
        for index in account.upgrades.indices {
            apply(table, to: &account.upgrades[index], preserveUnlisted: preserveUnlisted)
        }
    }

    private static func apply(_ table: Table, to item: inout Upgrade, preserveUnlisted: Bool) {
        // A previous level's duration is not the newly released level's duration.
        if let duration = table[String(item.dataID)]?[String(item.targetLevel)],
           duration.isFinite, duration > 0, duration >= item.rawSeconds - 60 {
            item.duration = max(duration, item.rawSeconds)
            item.durationEstimated = false
        } else if !preserveUnlisted {
            item.durationEstimated = true
        }
    }

    static func merge(base: Table, override: Table) -> Table {
        var merged = base
        for (itemID, levels) in override {
            var entry = merged[itemID] ?? [:]
            for (level, duration) in levels where duration.isFinite && duration > 0 {
                entry[level] = duration
            }
            merged[itemID] = entry
        }
        return merged
    }
}
