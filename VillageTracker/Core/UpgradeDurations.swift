import Foundation

enum UpgradeDurations {
    typealias Table = [String: [String: Double]]

    static func collect(_ object: Any, depth: Int = 0, into result: inout Table) {
        guard depth <= 7 else { return }
        if let array = object as? [Any] {
            array.forEach { collect($0, depth: depth + 1, into: &result) }
            return
        }
        guard let node = object as? [String: Any] else { return }
        let id = ExportParser.int(node["_id"] ?? node["id"])
        if id > 999999, let levels = node["levels"] as? [[String: Any]] {
            for (index, level) in levels.enumerated() {
                let value = ["upgrade_time", "build_time", "research_time"].compactMap { level[$0] }.map(ExportParser.number).first { $0 > 0 }
                if let value {
                    result[String(id), default: [:]][String(ExportParser.int(level["level"] ?? level["lvl"] ?? index + 1))] = value
                }
            }
        }
        for value in node.values where value is [Any] || value is [String: Any] {
            collect(value, depth: depth + 1, into: &result)
        }
    }

    static func apply(_ table: Table, to account: inout Account, preserveUnlisted: Bool = false) {
        for index in account.upgrades.indices {
            let item = account.upgrades[index]
            // A previous level's duration is not the newly released level's
            // duration. Missing target levels must retain the estimated label.
            if let duration = table[String(item.dataID)]?[String(item.targetLevel)],
               duration.isFinite, duration > 0, duration >= item.rawSeconds - 60 {
                account.upgrades[index].duration = max(duration, item.rawSeconds)
                account.upgrades[index].durationEstimated = false
            } else if !preserveUnlisted {
                account.upgrades[index].durationEstimated = true
            }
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
