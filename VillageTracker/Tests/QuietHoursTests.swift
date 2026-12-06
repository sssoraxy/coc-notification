import XCTest
@testable import VillageCore

final class QuietHoursTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }
    private func date(day: Int = 6, hour: Int, minute: Int = 0, second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
    }
    private func account(endingAt dates: [Date], now: Date) -> Account {
        Account(tag: "#QUIETTEST", name: "示例村庄", lastExport: now, updated: now,
                upgrades: dates.enumerated().map { index, end in
                    Upgrade(id: "upgrade\(index)", dataID: 1000008, level: 20, targetLevel: 21,
                            source: "test", category: .builder, rawSeconds: end.timeIntervalSince(now), end: end, duration: 86400)
                })
    }

    func testDisabledHoursDoNotMuteNotifications() {
        XCTAssertFalse(QuietHours().contains(date(hour: 23), calendar: calendar))
    }
    func testOvernightRangeIncludesStartAndExcludesEnd() {
        let quietHours = QuietHours(isEnabled: true)
        XCTAssertFalse(quietHours.contains(date(hour: 21, minute: 59, second: 59), calendar: calendar))
        XCTAssertTrue(quietHours.contains(date(hour: 22), calendar: calendar))
        XCTAssertTrue(quietHours.contains(date(day: 7, hour: 0), calendar: calendar))
        XCTAssertTrue(quietHours.contains(date(day: 7, hour: 7, minute: 59, second: 59), calendar: calendar))
        XCTAssertFalse(quietHours.contains(date(day: 7, hour: 8), calendar: calendar))
    }
    func testSameDayRangeKeepsOutsideHoursEnabled() {
        let quietHours = QuietHours(isEnabled: true, startMinute: 13 * 60, endMinute: 14 * 60)
        XCTAssertFalse(quietHours.contains(date(hour: 12, minute: 59), calendar: calendar))
        XCTAssertTrue(quietHours.contains(date(hour: 13), calendar: calendar))
        XCTAssertFalse(quietHours.contains(date(hour: 14), calendar: calendar))
    }
    func testEqualTimesMeanAllDayAndInvalidRangeDoesNotMute() {
        let allDay = QuietHours(isEnabled: true, startMinute: 0, endMinute: 0)
        XCTAssertTrue(allDay.contains(date(hour: 12), calendar: calendar))
        XCTAssertEqual(allDay.timeRangeText, "全天")
        XCTAssertFalse(QuietHours(isEnabled: true, startMinute: -1).contains(date(hour: 23), calendar: calendar))
        XCTAssertFalse(QuietHours(isEnabled: true, endMinute: 1440).contains(date(hour: 23), calendar: calendar))
    }
    func testOldSettingsRemainCompatibleAndQuietHoursPersist() throws {
        let data = Data("{\"theme\":\"elixir\",\"progress\":\"bars\",\"notificationsEnabled\":true,\"warAlertMinutes\":30,\"confirmImport\":true}".utf8)
        let old = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertFalse(old.notificationQuietHours.isEnabled)
        var database = Database()
        database.settings.quietHours = QuietHours(isEnabled: true, startMinute: 23 * 60 + 30, endMinute: 7 * 60 + 15)
        let restored = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(database))
        XCTAssertEqual(restored.settings.notificationQuietHours, database.settings.notificationQuietHours)
        XCTAssertEqual(restored.settings.notificationQuietHours.timeRangeText, "23:30–次日 07:15")
    }
    func testUpgradeCooldownAndWarRemindersAreMutedAtTheirFireTime() {
        let now = date(hour: 21)
        var village = account(endingAt: [date(hour: 21, minute: 30), date(hour: 23), date(day: 7, hour: 8)], now: now)
        village.clockTower = ClockTower(level: 8, cooldownEnd: date(hour: 23, minute: 30))
        village.helpers = ["apprentice": Helper(level: 8, cooldownEnd: date(day: 7, hour: 7)),
                           "assistant": Helper(level: 4, cooldownEnd: date(day: 7, hour: 9))]
        village.clan = Clan(tag: "#DEMOCLAN", name: "示例部落")
        var database = Database()
        database.accounts[village.tag] = village
        database.settings.quietHours = QuietHours(isEnabled: true)
        database.wars["#DEMOCLAN"] = WarCache(fetched: now,
            war: War(clanTag: "#DEMOCLAN", type: "war", state: "inWar", start: now, end: date(day: 7, hour: 0),
                     ours: "示例部落", theirs: "对方", oursStars: 0, theirsStars: 0, attacksPerMember: 2, members: [village.tag: 0]), note: "")
        let plan = NotificationPlan.all(database: database, now: now, calendar: calendar)
        XCTAssertEqual(plan.map(\.date), [date(hour: 21, minute: 30), date(day: 7, hour: 8), date(day: 7, hour: 9)])
        XCTAssertEqual(plan.compactMap(\.cooldown), [.assistant])
        XCTAssertFalse(plan.contains(where: \.war))
    }
    func testWarUsesAlertTimeInsteadOfWarEndTime() {
        let now = date(hour: 21)
        var village = account(endingAt: [], now: now)
        village.clan = Clan(tag: "#DEMOCLAN", name: "示例部落")
        var database = Database()
        database.accounts[village.tag] = village
        database.settings.quietHours = QuietHours(isEnabled: true)
        database.wars["#DEMOCLAN"] = WarCache(fetched: now,
            war: War(clanTag: "#DEMOCLAN", type: "war", state: "inWar", start: now, end: date(hour: 22, minute: 15),
                     ours: "示例部落", theirs: "对方", oursStars: 0, theirsStars: 0, attacksPerMember: 2, members: [:]), note: "")
        XCTAssertEqual(NotificationPlan.all(database: database, now: now, calendar: calendar).first?.date, date(hour: 21, minute: 45))
    }
    func testMutedRemindersDoNotOccupyQueueSlots() {
        let now = date(hour: 21)
        let muted = (0..<70).map { date(hour: 22).addingTimeInterval(Double($0 * 60)) }
        let audible = (0..<10).map { date(day: 7, hour: 8).addingTimeInterval(Double($0 * 60)) }
        let village = account(endingAt: muted + audible, now: now)
        var database = Database()
        database.accounts[village.tag] = village
        database.settings.quietHours = QuietHours(isEnabled: true)
        XCTAssertEqual(NotificationPlan.next(database: database, now: now, calendar: calendar).map(\.date), audible)
    }
    func testChangingQuietHoursInvalidatesAnAlreadyScheduledReminder() {
        let now = date(hour: 21)
        let village = account(endingAt: [date(hour: 23)], now: now)
        var database = Database()
        database.accounts[village.tag] = village
        let reminder = NotificationPlan.next(database: database, now: now, calendar: calendar)[0]
        XCTAssertTrue(NotificationPlan.stillValid(reminder.id, fireTime: reminder.date.timeIntervalSince1970, database: database, calendar: calendar))
        database.settings.quietHours = QuietHours(isEnabled: true)
        XCTAssertFalse(NotificationPlan.stillValid(reminder.id, fireTime: reminder.date.timeIntervalSince1970, database: database, calendar: calendar))
    }
    func testLeavingQuietHoursDoesNotReplayPastReminders() {
        let now = date(hour: 21)
        let village = account(endingAt: [date(hour: 23), date(day: 7, hour: 9)], now: now)
        var database = Database()
        database.accounts[village.tag] = village
        database.settings.quietHours = QuietHours(isEnabled: true)
        XCTAssertEqual(NotificationPlan.next(database: database, now: date(day: 7, hour: 8), calendar: calendar).map(\.date), [date(day: 7, hour: 9)])
    }
    func testLocalTimeZoneAndRepeatedDSTHour() throws {
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let format = ISO8601DateFormatter()
        let first = try XCTUnwrap(format.date(from: "2026-11-01T01:30:00-07:00"))
        let second = try XCTUnwrap(format.date(from: "2026-11-01T01:30:00-08:00"))
        let quietHours = QuietHours(isEnabled: true, startMinute: 60, endMinute: 120)
        XCTAssertTrue(quietHours.contains(first, calendar: localCalendar))
        XCTAssertTrue(quietHours.contains(second, calendar: localCalendar))
        XCTAssertFalse(quietHours.contains(first, calendar: calendar))
    }
}
