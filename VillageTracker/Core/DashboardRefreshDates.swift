import Foundation

// Refresh the list at state transitions and once a minute for relative labels.
// Second-by-second countdowns update inside their own small views instead.
struct DashboardRefreshDates: Sequence, IteratorProtocol {
    private var first: Date?
    private var minute: Date
    private let transitions: [Date]
    private var index = 0

    init(accounts: [Account], from start: Date) {
        first = start
        minute = start.addingTimeInterval(60)
        var dates: [Date] = []
        for account in accounts {
            dates += account.upgrades.map(\.end)
            dates += account.boosts.flatMap { [$0.start, $0.end] }
            dates += account.cooldowns.map(\.effectiveReadyAt)
            dates.append(account.lastExport.addingTimeInterval(86400))
            if let end = account.clockTower?.boostEnd { dates.append(end) }
        }
        transitions = Set(dates.filter { $0 > start }).sorted()
    }

    mutating func next() -> Date? {
        if let start = first { first = nil; return start }
        let next = index < transitions.count ? Swift.min(minute, transitions[index]) : minute
        if next >= minute { minute = minute.addingTimeInterval(60) }
        while index < transitions.count, transitions[index] <= next { index += 1 }
        return next
    }
}
