import Foundation

enum BoostEngine {
    private struct Interval { let start: Date; let end: Date; let extra: Double }
    static func addManual(_ kind: BoostKind, seconds: Double, now: Date, to account: inout Account) {
        let start = max(now, account.boosts.filter { $0.kind == kind }.map(\.end).max() ?? now)
        account.boosts.append(Boost(kind: kind, start: start, end: start.addingTimeInterval(seconds), manual: true))
        recompute(&account)
    }
    static func end(of item: Upgrade, in account: Account) -> Date {
        guard item.rawSeconds > 0 else { return item.end }
        let origin = account.lastExport
        var intervals = account.boosts.filter { $0.kind.category == item.category && $0.end > max($0.start, origin) }
            .map { Interval(start: max($0.start, origin), end: $0.end, extra: $0.kind.extraSpeed) }
        if [.bb, .starlab].contains(item.category), let end = account.clockTower?.boostEnd, end > origin {
            intervals.append(Interval(start: origin, end: end, extra: 9))
        }
        let helper = item.category == .builder ? account.helpers["apprentice"] : item.category == .lab ? account.helpers["assistant"] : nil
        if let helper, let end = item.helperEnd, end > origin {
            intervals.append(Interval(start: origin, end: end, extra: Double(helper.level)))
        }
        if item.helperRecurrent == true, let helper {
            // A helper works for one hour, then becomes available again on a 23-hour cycle.
            let helperWindow = 3600.0
            let helperPeriod = 23 * helperWindow
            let latestUsefulStart = origin.addingTimeInterval(item.rawSeconds)
            if let firstStart = helper.cooldownEnd ?? (helper.cooldownKnown == true ? origin : nil), firstStart >= origin {
                var start = firstStart
                while start < latestUsefulStart {
                    intervals.append(Interval(start: start, end: start.addingTimeInterval(helperWindow), extra: Double(helper.level)))
                    start = start.addingTimeInterval(helperPeriod)
                }
            }
        }
        let marks = Set(intervals.flatMap { [$0.start, $0.end] }.filter { $0 > origin }).sorted()
        var work = item.rawSeconds, time = origin
        for next in marks {
            let speed = 1 + intervals.filter { $0.start <= time && $0.end > time }.reduce(0) { $0 + $1.extra }
            let available = next.timeIntervalSince(time)
            if work <= speed * available { return time.addingTimeInterval(work / speed) }
            work -= speed * available
            time = next
        }
        return time.addingTimeInterval(work)
    }
    static func recompute(_ account: inout Account) {
        for index in account.upgrades.indices { account.upgrades[index].end = end(of: account.upgrades[index], in: account) }
        account.upgrades.sort { $0.end < $1.end }
    }
}
