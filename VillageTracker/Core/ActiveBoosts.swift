import Foundation

struct ActiveBoost: Identifiable, Equatable {
    var id: String
    var title: String
    var end: Date
}

extension Account {
    func activeBoosts(for category: UpgradeCategory, at date: Date) -> [ActiveBoost] {
        var result: [ActiveBoost] = []
        // Enum order puts potion before food, independently of JSON key order.
        for kind in BoostKind.allCases where kind.category == category {
            let intervals = boosts.filter { $0.kind == kind && $0.end > date }.sorted { $0.start < $1.start }
            guard var end = intervals.filter({ $0.start <= date }).map(\.end).max() else { continue }
            for interval in intervals where interval.start <= end { end = max(end, interval.end) }
            result.append(ActiveBoost(id: tag + "|" + kind.rawValue, title: kind.title, end: end))
        }
        if [.bb, .starlab].contains(category), date >= lastExport,
           let end = clockTower?.boostEnd, end > date {
            result.append(ActiveBoost(id: tag + "|clockTower", title: "时光钟楼", end: end))
        }
        return result
    }
}
