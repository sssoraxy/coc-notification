import Foundation

struct WorkSlots: Equatable {
    var permanent: Int
    var extra: Int
    var busy: Int
    var total: Int { permanent + extra }
    var free: Int { max(0, total - busy) }
    var availability: String { "\(free) / \(total)" }
    var extraNote: String { extra > 0 ? "（含活动工位 \(extra)）" : "" }
}

extension Account {
    func workSlots(for category: UpgradeCategory, at date: Date) -> WorkSlots {
        let permanent = category == .builder ? max(0, builderCount) : 1
        let override = category == .builder ? extraBuilderSlots : extraResearchSlots
        let snapshot = upgrades.filter { $0.category == category && $0.end > lastExport }
        let busy = snapshot.filter { $0.end > date }
        // Keep the exported capacity stable as jobs finish. Counting only the
        // remaining jobs would make the 7th builder / 2nd research slot disappear
        // at completion and incorrectly report zero free slots again.
        let observed = max(snapshot.filter(\.goblin).count, snapshot.count - permanent)
        let required = max(busy.filter(\.goblin).count, busy.count - permanent)
        let extra = max(0, max(override ?? observed, required))
        return WorkSlots(permanent: permanent, extra: extra, busy: busy.count)
    }
}
