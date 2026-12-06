import Foundation

enum WidgetAccountSelection {
    static let currentID = "__current_village__"
    static let allID = "__all_villages__"

    static func tag(for identifier: String?, in database: Database) -> String? {
        if identifier == allID { return nil }
        let requested = identifier == nil || identifier == currentID ? database.settings.widgetAccountTag : identifier
        guard let tag = requested, database.accounts[tag] != nil else { return nil }
        return tag
    }

    static func select(_ tag: String?, in database: inout Database) {
        database.settings.widgetAccountTag = tag.flatMap { database.accounts[$0] == nil ? nil : $0 }
    }
}

struct WidgetUpgradeItem: Identifiable {
    var account: Account
    var upgrade: Upgrade
    var id: String { account.tag + "|" + upgrade.id }
}

struct WidgetUpgradeSection: Identifiable {
    var category: UpgradeCategory
    var items: [WidgetUpgradeItem]
    var total: Int
    var id: String { category.rawValue }
}

enum WidgetListPlan {
    static let rowHeight = 22.5
    static let sectionHeight = 16.0

    // Keep one upgrade from every category that fits, then fill by completion
    // time. Measure rows and section headings separately to avoid widget overflow.
    static func sections(accounts: [Account], at date: Date, availableHeight: Double, maximumRows: Int = 12,
                         sectionExtraHeights: [UpgradeCategory: Double] = [:],
                         rowHeight: Double = WidgetListPlan.rowHeight, sectionHeight: Double = WidgetListPlan.sectionHeight,
                         columns: Int = 1) -> [WidgetUpgradeSection] {
        let height = availableHeight + 4
        guard rowHeight > 0, sectionHeight >= 0, height >= rowHeight + sectionHeight, maximumRows > 0 else { return [] }
        let columns = max(1, columns)
        var items: [WidgetUpgradeItem] = []
        for account in accounts {
            for upgrade in account.active(at: date) { items.append(WidgetUpgradeItem(account: account, upgrade: upgrade)) }
        }
        items.sort { a, b in
            if a.upgrade.end != b.upgrade.end { return a.upgrade.end < b.upgrade.end }
            return a.id < b.id
        }
        let grouped: [UpgradeCategory: [WidgetUpgradeItem]] = Dictionary(grouping: items) { $0.upgrade.category }
        let orderedCategories: [UpgradeCategory] = grouped.keys.sorted { a, b in
            let first = grouped[a]!.first!, second = grouped[b]!.first!
            if first.upgrade.end != second.upgrade.end { return first.upgrade.end < second.upgrade.end }
            return a.rawValue < b.rawValue
        }
        var categories: [UpgradeCategory] = []
        var usedHeight = 0.0
        for category in orderedCategories {
            let cost = rowHeight + sectionHeight + max(0, sectionExtraHeights[category] ?? 0)
            if categories.count < maximumRows, usedHeight + cost <= height {
                categories.append(category)
                usedHeight += cost
            }
        }
        let categorySet = Set(categories)
        var selected = Set(categories.compactMap { grouped[$0]?.first?.id })
        var counts = Dictionary(uniqueKeysWithValues: categories.map { ($0, 1) })
        for item in items where categorySet.contains(item.upgrade.category) && selected.count < maximumRows && !selected.contains(item.id) {
            let count = counts[item.upgrade.category] ?? 0
            let cost = count % columns == 0 ? rowHeight : 0
            guard usedHeight + cost <= height else { continue }
            selected.insert(item.id)
            counts[item.upgrade.category] = count + 1
            usedHeight += cost
        }
        return UpgradeCategory.allCases.compactMap { category in
            guard categorySet.contains(category), let group = grouped[category] else { return nil }
            return WidgetUpgradeSection(category: category, items: group.filter { selected.contains($0.id) }, total: group.count)
        }
    }
}
