import XCTest
@testable import VillageCore

final class CooldownTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func snapshot(clock: String = "\"clocktower_cooldown\":7200", towerTimer: Int = 0) throws -> Account {
        try ExportParser.parse("""
        {"tag":"#COOLDOWN","timestamp":1800000000,"buildings":[],
        "buildings2":[{"data":1000039,"lvl":8,"timer":\(towerTimer)}],
        "boosts":{\(clock)},"helpers":[{"data":93000000,"lvl":8,"helper_cooldown":300},{"data":93000001,"lvl":4,"helper_cooldown":600}]}
        """, now: now)
    }
    func testParsesAllThreeCooldowns() throws {
        let a = try snapshot()
        XCTAssertEqual(a.clockTower?.level, 8)
        XCTAssertEqual(a.clockTower?.cooldownEnd, now.addingTimeInterval(7200))
        XCTAssertEqual(a.cooldowns.map(\.kind), [.clockTower, .apprentice, .assistant])
        XCTAssertEqual(a.cooldowns.map(\.effectiveReadyAt), [7200, 300, 600].map { now.addingTimeInterval(Double($0)) })
        XCTAssertNil(a.unknownBoosts["clocktower_cooldown"])
    }
    func testCooldownReadyDoesNotCreateNotificationsOnImport() throws {
        let a = try snapshot(clock: "\"clocktower_cooldown\":0")
        var database = Database()
        database.accounts[a.tag] = a
        let plan = NotificationPlan.all(database: database, now: now)
        XCTAssertEqual(plan.compactMap(\.cooldown), [.apprentice, .assistant])
        XCTAssertEqual(a.cooldowns[0].effectiveReadyAt, now)
    }
    func testSchedulesAllCooldownsInTimeOrder() throws {
        let a = try snapshot()
        var database = Database()
        database.accounts[a.tag] = a
        let plan = NotificationPlan.next(database: database, now: now)
        XCTAssertEqual(plan.count, 3)
        XCTAssertEqual(plan.compactMap(\.cooldown), [.apprentice, .assistant, .clockTower])
        XCTAssertTrue(plan.allSatisfy { $0.title.contains("已就绪") })
        XCTAssertEqual(plan.map(\.body), [
            "家乡的建筑工人学徒冷却已结束，可以回到游戏使用。",
            "家乡的实验助手冷却已结束，可以回到游戏使用。",
            "建筑大师基地的时光钟楼冷却已结束，可以回到游戏使用。"
        ])
        XCTAssertEqual(plan[0].date, now.addingTimeInterval(300))
    }
    func testClockTowerNotUsableWhileUpgrading() throws {
        let a = try snapshot(towerTimer: 10800)
        XCTAssertEqual(a.cooldowns[0].readyAt, now.addingTimeInterval(7200))
        XCTAssertEqual(a.cooldowns[0].effectiveReadyAt, now.addingTimeInterval(10800))
    }
    func testNoTowerAndNoHelpersCreatesNoCooldowns() throws {
        let a = try ExportParser.parse("{\"tag\":\"#A\",\"buildings\":[],\"timestamp\":1800000000}", now: now)
        XCTAssertTrue(a.cooldowns.isEmpty)
    }
    func testOldDatabaseDecodesAndMigratesUnknownClockCooldown() throws {
        var a = try snapshot()
        a.clockTower = nil
        a.unknownBoosts["clocktower_cooldown"] = 900
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(a)) as! [String: Any]
        json.removeValue(forKey: "clockTower")
        let restored = try JSONDecoder().decode(Account.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(restored.cooldowns.first?.effectiveReadyAt, now.addingTimeInterval(900))
    }
    func testReimportReplacesCooldownInsteadOfKeepingOldDeadline() throws {
        var database = Database()
        var a = try snapshot()
        ExportParser.merge(a, into: &database)
        let oldID = NotificationPlan.next(database: database, now: now)[0].id
        a.lastExport = now.addingTimeInterval(60)
        a.helpers["apprentice"]?.cooldownEnd = now.addingTimeInterval(86400)
        ExportParser.merge(a, into: &database)
        XCTAssertFalse(NotificationPlan.next(database: database, now: now).contains { $0.id == oldID })
    }
    func testRecentlyDueCooldownIsPreservedUntilDelivery() throws {
        var database = Database()
        let a = try snapshot()
        database.accounts[a.tag] = a
        let plan = NotificationPlan.next(database: database, now: now)[0]
        XCTAssertTrue(NotificationPlan.stillValid(plan.id, fireTime: plan.date.timeIntervalSince1970, database: database))
        database.accounts[a.tag]?.helpers["apprentice"]?.cooldownEnd = now.addingTimeInterval(1000)
        XCTAssertFalse(NotificationPlan.stillValid(plan.id, fireTime: plan.date.timeIntervalSince1970, database: database))
    }
    func testRemovingAccountCancelsCooldownRequests() throws {
        var database = Database()
        let a = try snapshot()
        database.accounts[a.tag] = a
        let plan = NotificationPlan.next(database: database, now: now)[0]
        database.accounts.removeValue(forKey: a.tag)
        XCTAssertFalse(NotificationPlan.stillValid(plan.id, fireTime: plan.date.timeIntervalSince1970, database: database))
    }
    func testNotificationsDisabledCancelsCooldownsToo() throws {
        var database = Database()
        let a = try snapshot()
        database.accounts[a.tag] = a
        database.settings.notificationsEnabled = false
        XCTAssertTrue(NotificationPlan.next(database: database, now: now).isEmpty)
    }
    func testFormattingIncludesEveryUnitAndStopsAtZero() {
        XCTAssertEqual(DisplayTime.remaining(until: now.addingTimeInterval(93784), now: now), "1天 02小时 03分 04秒")
        XCTAssertEqual(DisplayTime.remaining(until: now.addingTimeInterval(61), now: now), "0天 00小时 01分 01秒")
        XCTAssertEqual(DisplayTime.remaining(until: now.addingTimeInterval(0.1), now: now), "0天 00小时 00分 01秒")
        XCTAssertEqual(DisplayTime.remaining(until: now, now: now, finishedText: "已就绪"), "已就绪")
        XCTAssertEqual(DisplayTime.remaining(until: now.addingTimeInterval(-1), now: now), "已完成")
    }
    func testSystemCountdownBoundariesAndDayRollover() throws {
        if #available(macOS 15.0, iOS 18.0, *) {
            let format = CountdownFormat.components
            let end = now.addingTimeInterval(86401)
            XCTAssertEqual(format.format(now..<end), "-1天1秒")
            XCTAssertEqual(format.format(now.addingTimeInterval(1)..<end), "-1天")
            XCTAssertEqual(format.format(now.addingTimeInterval(2)..<end), "-23小时59分钟59秒")
            XCTAssertEqual(format.format(end..<end), "0秒")
            XCTAssertEqual(format.format(now..<now.addingTimeInterval(93784)), "-1天2小时3分钟4秒")
        }
    }
    func testBoostCountdownUsesTotalHoursAndStopsAtZero() {
        XCTAssertEqual(DisplayTime.remaining(until: now.addingTimeInterval(93784), now: now, showsDays: false), "26小时 03分 04秒")
        XCTAssertEqual(DisplayTime.remaining(until: now.addingTimeInterval(61), now: now, showsDays: false), "00小时 01分 01秒")
        XCTAssertEqual(DisplayTime.remaining(until: now.addingTimeInterval(0.1), now: now, showsDays: false), "00小时 00分 01秒")
        XCTAssertEqual(DisplayTime.remaining(until: now, now: now, finishedText: "已结束", showsDays: false), "已结束")
    }
    func testWidgetBoostCountdownUsesHoursWithFixedDeadline() throws {
        if #available(macOS 15.0, iOS 18.0, *) {
            let format = CountdownFormat.components(showsDays: false)
            XCTAssertEqual(format.format(now..<now.addingTimeInterval(93784)), "-26小时3分钟4秒")
            for seconds in [1.0, 60, 3600, 86400, 93784] {
                let end = now.addingTimeInterval(seconds)
                let next = try XCTUnwrap(format.discreteInput(after: now..<end))
                XCTAssertEqual(next.upperBound, end)
                XCTAssertGreaterThan(next.lowerBound, now)
                XCTAssertFalse(format.format(next).contains("天"))
            }
        }
    }
    func testDynamicCountdownKeepsItsDeadlineFixed() throws {
        if #available(macOS 15.0, iOS 18.0, *) {
            let format = CountdownFormat.components
            for seconds in [1.0, 60, 3600, 86400, 93784] {
                let end = now.addingTimeInterval(seconds)
                let next = try XCTUnwrap(format.discreteInput(after: now..<end))
                let previous = try XCTUnwrap(format.discreteInput(before: now..<end))
                XCTAssertEqual(next.upperBound, end, "WidgetKit requires a fixed deadline")
                XCTAssertEqual(previous.upperBound, end)
                XCTAssertGreaterThan(next.lowerBound, now)
                XCTAssertLessThan(previous.lowerBound, now)
                XCTAssertNotEqual(format.format(next), format.format(now..<end))
            }
            XCTAssertNil(format.discreteInput(after: now..<now.addingTimeInterval(0.1)))
        }
    }
    func testWidgetTwoDigitUnitsKeepZeroAndSingleDigitSecondsPadded() throws {
        if #available(macOS 15.0, iOS 18.0, *) {
            let withDays = CountdownFormat.units
            XCTAssertEqual(withDays.format(.seconds(-93789)), "-01天02小时03分钟09秒")
            XCTAssertEqual(withDays.format(.seconds(-93788)), "-01天02小时03分钟08秒")
            XCTAssertEqual(withDays.format(.seconds(-86400)), "-01天00小时00分钟00秒")
            XCTAssertEqual(withDays.format(.seconds(-60)), "-00天00小时01分钟00秒")
            XCTAssertEqual(withDays.format(.seconds(-9)), "-00天00小时00分钟09秒")
            XCTAssertEqual(withDays.format(.seconds(-0.2)), "-00天00小时00分钟01秒")

            let hoursOnly = CountdownFormat.units(showsDays: false)
            XCTAssertEqual(hoursOnly.format(.seconds(-93789)), "-26小时03分钟09秒")
            XCTAssertEqual(hoursOnly.format(.seconds(-3600)), "-01小时00分钟00秒")
            XCTAssertEqual(hoursOnly.format(.seconds(-8)), "-00小时00分钟08秒")

            for seconds in [-93789.2, -86400.0, -3600.0, -60.0, -9.4, -1.0] {
                let current = Duration.seconds(seconds)
                let next = try XCTUnwrap(withDays.discreteInput(after: current))
                XCTAssertGreaterThan(next, current)
                XCTAssertNotEqual(withDays.format(next), withDays.format(current))
            }
        }
    }
    func testAccountNotificationSettingsDefaultsAndOldJSONCompatibility() throws {
        let account = try snapshot()
        XCTAssertTrue(account.notifications.helperCooldowns)
        XCTAssertTrue(account.notifications.clockTowerCooldown)
        XCTAssertTrue(account.notifications.builderBaseUpgrades)
        XCTAssertFalse(account.notifications.hasMutedOption)

        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(account)) as! [String: Any]
        json.removeValue(forKey: "notificationSettings")
        let restored = try JSONDecoder().decode(Account.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(restored.notificationSettings)
        XCTAssertEqual(restored.notifications, AccountNotificationSettings())
    }
    func testHelperCooldownToggleMutesBothApprenticeAndAssistant() throws {
        var account = try snapshot()
        account.notificationSettings = AccountNotificationSettings(helperCooldowns: false, clockTowerCooldown: true, builderBaseUpgrades: true)
        var database = Database()
        database.accounts[account.tag] = account

        let plan = NotificationPlan.all(database: database, now: now)
        XCTAssertEqual(plan.compactMap(\.cooldown), [.clockTower])
        XCTAssertTrue(account.notifications.hasMutedOption)
    }
    func testClockTowerToggleMutesOnlyClockTower() throws {
        var account = try snapshot()
        account.notificationSettings = AccountNotificationSettings(helperCooldowns: true, clockTowerCooldown: false, builderBaseUpgrades: true)
        var database = Database()
        database.accounts[account.tag] = account

        let plan = NotificationPlan.all(database: database, now: now)
        XCTAssertEqual(plan.compactMap(\.cooldown), [.apprentice, .assistant])
    }
    func testBuilderBaseToggleMutesBBAndStarLabWithoutAffectingHomeVillage() throws {
        var account = try ExportParser.parse("""
        {"tag":"#MIXED","timestamp":1800000000,
        "buildings":[{"data":1000008,"lvl":10,"timer":3600}],
        "buildings2":[{"data":1000044,"lvl":5,"timer":3600}],
        "units2":[{"data":4000031,"lvl":8,"timer":7200}]}
        """, now: now)
        var database = Database()
        database.accounts[account.tag] = account

        let allPlan = NotificationPlan.all(database: database, now: now)
        XCTAssertEqual(allPlan.count, 2)
        XCTAssertTrue(allPlan[0].title.contains("2 项升级完成"))

        account.notificationSettings = AccountNotificationSettings(helperCooldowns: true, clockTowerCooldown: true, builderBaseUpgrades: false)
        database.accounts[account.tag] = account

        let filteredPlan = NotificationPlan.all(database: database, now: now)
        XCTAssertEqual(filteredPlan.count, 1)
        XCTAssertEqual(filteredPlan[0].date, now.addingTimeInterval(3600))
        XCTAssertFalse(filteredPlan[0].title.contains("2 项"))
        XCTAssertFalse(NotificationPlan.stillValid(allPlan[1].id, fireTime: allPlan[1].date.timeIntervalSince1970, database: database))
    }
    func testMergePreservesAccountNotificationSettingsAndKeepsAccountsIsolated() throws {
        var database = Database()
        var first = try snapshot()
        first.notificationSettings = AccountNotificationSettings(helperCooldowns: false, clockTowerCooldown: false, builderBaseUpgrades: false)
        ExportParser.merge(first, into: &database)

        let newer = try ExportParser.parse("""
        {"tag":"#COOLDOWN","timestamp":1800000060,"buildings":[],
        "buildings2":[{"data":1000039,"lvl":8}],
        "boosts":{"clocktower_cooldown":7200},"helpers":[{"data":93000000,"lvl":8,"helper_cooldown":300},{"data":93000001,"lvl":4,"helper_cooldown":600}]}
        """, now: now.addingTimeInterval(60))
        XCTAssertTrue(ExportParser.merge(newer, into: &database))
        XCTAssertEqual(database.accounts["#COOLDOWN"]?.notificationSettings, first.notificationSettings)

        let second = try ExportParser.parse("""
        {"tag":"#OTHER","timestamp":1800000060,"buildings":[],
        "buildings2":[{"data":1000039,"lvl":8}],
        "boosts":{"clocktower_cooldown":7200},"helpers":[{"data":93000000,"lvl":8,"helper_cooldown":300}]}
        """, now: now.addingTimeInterval(60))
        ExportParser.merge(second, into: &database)

        let plan = NotificationPlan.all(database: database, now: now.addingTimeInterval(60))
        XCTAssertTrue(plan.allSatisfy { $0.accountTag == "#OTHER" })
        XCTAssertEqual(plan.compactMap(\.cooldown), [.apprentice, .clockTower])
    }
}
