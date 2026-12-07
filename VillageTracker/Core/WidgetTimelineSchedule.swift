import Foundation

enum WidgetTimelineSchedule {
    static func dates(database: Database, accountTag: String?, from now: Date,
                      dynamicCountdown: Bool) -> [Date] {
        let horizon = now.addingTimeInterval(3 * 3600)
        var dates: Set<Date> = [now]
        let accounts = accountTag.flatMap { database.accounts[$0] }.map { [$0] } ?? database.orderedAccounts
        // Dynamic countdown text keeps ticking, but percentages, bars and rings
        // are snapshots of entry.date. Keep them fresh while upgrades are active.
        // Once all upgrades finish, the slower cadence avoids redundant renders.
        if dynamicCountdown, let lastCompletion = accounts.flatMap(\.upgrades).map(\.end).max() {
            for minutes in stride(from: 5, through: 180, by: 5) {
                let date = now.addingTimeInterval(Double(minutes) * 60)
                if date < lastCompletion { dates.insert(date) }
            }
        }
        let step = dynamicCountdown ? 30 : 1
        for minutes in stride(from: step, through: 180, by: step) {
            dates.insert(now.addingTimeInterval(Double(minutes) * 60))
        }
        func include(_ date: Date) {
            if date > now && date < horizon { dates.insert(date.addingTimeInterval(1)) }
        }
        for account in accounts {
            account.upgrades.forEach { include($0.end) }
            account.cooldowns.forEach { include($0.effectiveReadyAt) }
            account.boosts.forEach { include($0.start); include($0.end) }
            if let end = account.clockTower?.boostEnd { include(end) }
            if let clan = account.clan, let end = database.wars[clan.tag]?.war?.end { include(end) }
        }
        // Keep the archive bounded: dynamic text makes each entry expensive.
        // The provider requests a reload at the final retained entry, so a full
        // batch continues from there instead of waiting for the 3-hour horizon.
        return Array(dates.sorted().prefix(dynamicCountdown ? 16 : 60))
    }
}
