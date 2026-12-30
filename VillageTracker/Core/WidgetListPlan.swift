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

    // WidgetKit supplies the family but no intent for a placeholder. Never
    // reuse one card's selection for a different card of the same size.
    static func placeholderAccounts(_ cards: [(family: Int, identifier: String?)]) -> [Int: String] {
        Dictionary(grouping: cards, by: { $0.family }).compactMapValues { group in
            guard let identifier = group.first?.identifier,
                  group.allSatisfy({ $0.identifier == identifier }) else { return nil }
            return identifier
        }
    }

    static func canDisplayFallback(for identifier: String?, in database: Database) -> Bool {
        guard let identifier else { return database.accounts.count == 1 }
        if identifier == currentID || identifier == allID { return !database.accounts.isEmpty }
        return database.accounts[identifier] != nil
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
    private static let categoryGroups: [[UpgradeCategory]] = [[.builder, .lab, .pets], [.bb, .starlab], [.other]]

    static func items(accounts: [Account], at date: Date) -> [WidgetUpgradeItem] {
        accounts.flatMap { account in
            account.active(at: date).map { WidgetUpgradeItem(account: account, upgrade: $0) }
        }.sorted { a, b in
            let first = priority(a.upgrade.category), second = priority(b.upgrade.category)
            if first != second { return first < second }
            if a.upgrade.end != b.upgrade.end { return a.upgrade.end < b.upgrade.end }
            return a.id < b.id
        }
    }

    private static func priority(_ category: UpgradeCategory) -> Int {
        categoryGroups.firstIndex { $0.contains(category) } ?? categoryGroups.count
    }

    // Reserve each Home Village category, then fill its upgrades before allowing
    // Builder Base to use the remaining space. Replan from every fresh snapshot.
    static func sections(accounts: [Account], at date: Date, availableHeight: Double, maximumRows: Int = 12,
                         sectionExtraHeights: [UpgradeCategory: Double] = [:],
                         rowHeight: Double = WidgetListPlan.rowHeight, sectionHeight: Double = WidgetListPlan.sectionHeight,
                         columns: Int = 1) -> [WidgetUpgradeSection] {
        let height = availableHeight + 4
        guard rowHeight > 0, sectionHeight >= 0, height >= rowHeight + sectionHeight, maximumRows > 0 else { return [] }
        let columns = max(1, columns)
        let items = items(accounts: accounts, at: date)
        let grouped: [UpgradeCategory: [WidgetUpgradeItem]] = Dictionary(grouping: items) { $0.upgrade.category }
        var selected = Set<String>()
        var counts: [UpgradeCategory: Int] = [:]
        var usedHeight = 0.0
        for categories in categoryGroups {
            for category in categories {
                guard let first = grouped[category]?.first else { continue }
                let cost = rowHeight + sectionHeight + max(0, sectionExtraHeights[category] ?? 0)
                guard selected.count < maximumRows, usedHeight + cost <= height else { continue }
                selected.insert(first.id)
                counts[category] = 1
                usedHeight += cost
            }
            for item in items where categories.contains(item.upgrade.category) && selected.count < maximumRows && !selected.contains(item.id) {
                guard let count = counts[item.upgrade.category] else { continue }
                let cost = count % columns == 0 ? rowHeight : 0
                guard usedHeight + cost <= height else { continue }
                selected.insert(item.id)
                counts[item.upgrade.category] = count + 1
                usedHeight += cost
            }
        }
        return UpgradeCategory.allCases.compactMap { category in
            guard counts[category] != nil, let group = grouped[category] else { return nil }
            return WidgetUpgradeSection(category: category, items: group.filter { selected.contains($0.id) }, total: group.count)
        }
    }
}

enum WidgetHeaderPlan {
    // The first line also contains the category and optional free-slot count.
    // Keep each boost name/countdown together; only an oversized name truncates.
    static func rows(width: Double, headingWidth: Double, trailingWidth: Double = 0,
                     itemWidths: [Double], spacing: Double = 5, startBelowHeading: Bool = false) -> [[Int]] {
        let width = max(0, width)
        var rows: [[Int]] = startBelowHeading && !itemWidths.isEmpty ? [[], []] : [[]]
        var used = rows.count > 1 ? 0 : headingWidth + (trailingWidth > 0 ? trailingWidth + spacing : 0)
        for (index, itemWidth) in itemWidths.enumerated() {
            let gap = rows.count == 1 || !rows[rows.count - 1].isEmpty ? spacing : 0
            if used + gap + itemWidth > width {
                rows.append([index])
                used = min(width, itemWidth)
            } else {
                rows[rows.count - 1].append(index)
                used += gap + itemWidth
            }
        }
        return rows
    }
}
