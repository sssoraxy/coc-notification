import Foundation

enum SimulationPotion: String, CaseIterable, Identifiable {
    case builderPotion, researchPotion, petPotion
    var id: String { rawValue }
    var kind: BoostKind {
        switch self {
        case .builderPotion: return .builderPotion
        case .researchPotion: return .researchPotion
        case .petPotion: return .petPotion
        }
    }
    var title: String { kind.title }
    var category: UpgradeCategory { kind.category }
    static func forCategory(_ category: UpgradeCategory) -> Self? {
        allCases.first { $0.category == category }
    }
}

struct BoostSimulation {
    let original: Account
    static let secondsPerPotion: TimeInterval = 3600
    static let maximumCount = 24
    private(set) var potions: [Boost] = []
    var isActive: Bool { !potions.isEmpty }
    func count(of potion: SimulationPotion) -> Int {
        potions.filter { $0.kind == potion.kind }.count
    }

    var preview: Account {
        guard isActive else { return original }
        var copy = original
        copy.boosts += potions
        let categories = Set(potions.map { $0.kind.category })
        for index in copy.upgrades.indices {
            guard categories.contains(copy.upgrades[index].category) else { continue }
            copy.upgrades[index].end = BoostEngine.end(of: copy.upgrades[index], in: copy)
        }
        copy.upgrades.sort { $0.end < $1.end }
        return copy
    }

    mutating func addPotion(_ potion: SimulationPotion, now: Date = Date()) {
        guard count(of: potion) < Self.maximumCount else { return }
        let start = max(now, (original.boosts + potions).filter { $0.kind == potion.kind }.map(\.end).max() ?? now)
        potions.append(Boost(kind: potion.kind, start: start, end: start.addingTimeInterval(Self.secondsPerPotion), manual: true))
    }

    mutating func removePotion(_ potion: SimulationPotion) {
        if let index = potions.lastIndex(where: { $0.kind == potion.kind }) { potions.remove(at: index) }
    }
    func matches(_ account: Account) -> Bool {
        original.lastExport == account.lastExport && original.upgrades == account.upgrades &&
        original.boosts == account.boosts && original.helpers == account.helpers && original.clockTower == account.clockTower
    }
}

enum CompletionTime {
    static func text(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        return String(format: "%02d-%02d %02d:%02d", parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0)
    }
}
