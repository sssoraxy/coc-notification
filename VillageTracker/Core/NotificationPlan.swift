import Foundation

struct PlannedNotification: Equatable {
    var id: String
    var date: Date
    var title: String
    var body: String
    var accountTag: String
    var upgradeID: String?
    var war = false
    var cooldowns: [CooldownKind] = []
}

enum NotificationPlan {
    static let prefix = "village."
    // Reserve four slots for a test/import message and requests already being delivered.
    static let limit = 60
    static func all(database: Database, now: Date, calendar: Calendar = .current) -> [PlannedNotification] {
        guard database.settings.notificationsEnabled else { return [] }
        var plan: [PlannedNotification] = []
        for account in database.orderedAccounts {
            // Only combine upgrades that finish in the same second. Never delay an earlier
            // completion until the end of a one-minute bucket.
            let activeUpgrades = account.active(at: now).filter { account.notifications.allows(upgrade: $0) }
            let groups = Dictionary(grouping: activeUpgrades) { Int64(ceil($0.end.timeIntervalSince1970)) }
            for (second, items) in groups {
                let sorted = items.sorted { $0.id < $1.id }
                let date = Date(timeIntervalSince1970: Double(second))
                var body = sorted.map(\.label).joined(separator: "、") + "，已完成。"
                if items.contains(where: { $0.category == .builder }), account.builderCount > 0 {
                    let slots = account.workSlots(for: .builder, at: date)
                    body += "\n预计 \(slots.availability) 名建筑工人空闲\(slots.extraNote)。"
                }
                if items.contains(where: { $0.category == .lab }) {
                    let slots = account.workSlots(for: .lab, at: date)
                    body += "\n预计 \(slots.availability) 个研究位空闲\(slots.extraNote)。"
                }
                plan.append(PlannedNotification(id: "\(prefix)upgrade|\(account.tag)|\(second)", date: date,
                    title: "\(account.name)：" + (sorted.count == 1 ? "\(sorted[0].name) 升级完成" : "\(sorted.count) 项升级完成"),
                    body: body, accountTag: account.tag, upgradeID: sorted.first?.id))
            }
            plan.append(contentsOf: cooldownReminders(for: account, now: now))
        }
        let minutes = database.settings.warAlertMinutes
        if minutes > 0 {
            for cache in database.wars.values {
                guard let war = cache.war, war.end > now, war.state == "inWar" || war.state == "preparation" else { continue }
                let accounts = database.orderedAccounts.filter { $0.clan?.tag == war.clanTag }
                guard let first = accounts.first else { continue }
                let date = war.end.addingTimeInterval(-Double(minutes) * 60)
                guard date > now else { continue }
                let left = accounts.compactMap { a -> String? in
                    guard let count = war.attacksLeft(for: a.tag), count > 0 else { return nil }
                    return "\(a.name) \(count) 次"
                }.joined(separator: "、")
                plan.append(PlannedNotification(id: "\(prefix)war|\(war.clanTag)|\(Int64(war.end.timeIntervalSince1970))", date: date,
                    title: "\(war.title) 将在 \(minutes) 分钟后结束", body: "\(war.ours) vs \(war.theirs) · ★ \(war.oursStars)–\(war.theirsStars)\n剩余进攻（上次检查）：\(left.isEmpty ? "无" : left)",
                    accountTag: first.tag, war: true))
            }
        }
        let quietHours = database.settings.notificationQuietHours
        return plan.filter { !quietHours.contains($0.date, calendar: calendar) }
            .sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
    }
    private static func cooldownReminders(for account: Account, now: Date) -> [PlannedNotification] {
        struct Group: Hashable {
            let second: Int64
            let isClockTower: Bool
        }
        let upcoming = account.cooldowns.filter {
            $0.effectiveReadyAt > now && account.notifications.allows(cooldown: $0.kind)
        }
        // Merge helpers only at the same scheduled second. The Clock Tower has its own reminder.
        let groups = Dictionary(grouping: upcoming) { cooldown in
            Group(second: Int64(ceil(cooldown.effectiveReadyAt.timeIntervalSince1970)),
                  isClockTower: cooldown.kind == .clockTower)
        }
        return groups.map { group, items in
            let kinds = items.map(\.kind)
            let first = kinds[0]
            let identifier = kinds.count == 1 ? first.rawValue : "helpers"
            let title = kinds.count == 1 ? "\(first.title) 已就绪" : "两位助手已就绪"
            let names = kinds.map(\.title).joined(separator: "和")
            return PlannedNotification(id: "\(prefix)cooldown|\(account.tag)|\(identifier)|\(group.second)",
                date: Date(timeIntervalSince1970: Double(group.second)), title: "\(account.name)：\(title)",
                body: "\(first.village)的\(names)冷却已结束，可以回到游戏使用。",
                accountTag: account.tag, cooldowns: kinds)
        }
    }
    static func next(database: Database, now: Date, calendar: Calendar = .current) -> [PlannedNotification] {
        Array(all(database: database, now: now, calendar: calendar).prefix(limit))
    }

    static func stillValid(_ id: String, fireTime: Double, database: Database, calendar: Calendar = .current) -> Bool {
        guard database.settings.notificationsEnabled else { return false }
        return all(database: database, now: Date(timeIntervalSince1970: fireTime - 1), calendar: calendar)
            .contains { $0.id == id && abs($0.date.timeIntervalSince1970 - fireTime) < 0.1 }
    }
}
