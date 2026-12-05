import Foundation

enum WidgetTimelineSchedule {
    static func dates(database: Database, accountTag: String?, from now: Date,
                      dynamicCountdown: Bool) -> [Date] {
        let horizon = now.addingTimeInterval(3 * 3600)
        var dates: Set<Date> = [now]
        // Dynamic text already ticks each second. Only the progress bars and
        // other static content need periodic snapshots; archiving dozens of
        // identical countdown views can exhaust WidgetKit's rendering budget.
        let step = dynamicCountdown ? 30 : 1
        for minutes in stride(from: step, through: 180, by: step) {
            dates.insert(now.addingTimeInterval(Double(minutes) * 60))
        }
        let accounts = accountTag.flatMap { database.accounts[$0] }.map { [$0] } ?? database.orderedAccounts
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
        // The provider requests a reload at the final entry if the cap is hit,
        // so dense batches of completions never skip an earlier state change.
        return Array(dates.sorted().prefix(dynamicCountdown ? 16 : 60))
    }
}
