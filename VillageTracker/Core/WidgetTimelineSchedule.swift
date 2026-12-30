import Foundation

enum WidgetTimelineSchedule {
    static func reloadDate(from now: Date, lastEntry: Date?, configurable: Bool) -> Date {
        // Progress entries reuse one export. Keep the future entries for slow
        // hosts, but request a fresh read sooner if a configured reload was lost.
        let nextRead = now.addingTimeInterval(30 * 60)
        guard let lastEntry else { return nextRead }
        return configurable ? min(lastEntry, nextRead) : lastEntry
    }

    static func dates(database: Database, accountTag: String?, from now: Date,
                      dynamicCountdown: Bool, recovering: Bool = false) -> [Date] {
        // A backup or unavailable container is temporary. Request fresh data
        // after five minutes while retaining earlier completion transitions.
        let minutesAhead = recovering ? 5 : 180
        let horizon = now.addingTimeInterval(Double(minutesAhead * 60))
        var dates: Set<Date> = [now, horizon]
        let accounts = accountTag.flatMap { database.accounts[$0] }.map { [$0] } ?? database.orderedAccounts
        // Dynamic countdown text keeps ticking, but percentages, bars and rings
        // are snapshots of entry.date. Keep them fresh while upgrades are active.
        // Once all upgrades finish, the slower cadence avoids redundant renders.
        if dynamicCountdown, let lastCompletion = accounts.flatMap(\.upgrades).map(\.end).max() {
            for minutes in stride(from: 5, through: minutesAhead, by: 5) {
                let date = now.addingTimeInterval(Double(minutes) * 60)
                if date < lastCompletion { dates.insert(date) }
            }
        }
        let step = dynamicCountdown ? 30 : 1
        for minutes in stride(from: step, through: minutesAhead, by: step) {
            dates.insert(now.addingTimeInterval(Double(minutes) * 60))
        }
        func include(_ date: Date) {
            if date > now && date < horizon { dates.insert(min(date.addingTimeInterval(1), horizon)) }
        }
        for account in accounts {
            account.upgrades.forEach { include($0.end) }
            account.cooldowns.forEach { include($0.effectiveReadyAt) }
            account.boosts.forEach { include($0.start); include($0.end) }
            if let end = account.clockTower?.boostEnd { include(end) }
            if let clan = account.clan, let end = database.wars[clan.tag]?.war?.end { include(end) }
        }
        // Keep the archive bounded: dynamic text makes each entry expensive.
        // Request the next batch no later than the final retained entry.
        return Array(dates.sorted().prefix(dynamicCountdown ? 16 : 60))
    }
}
