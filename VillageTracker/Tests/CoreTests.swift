import XCTest
@testable import VillageCore

final class CoreTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func export(_ extra: String = "", tag: String = "#ABC123", time: Double = 1_800_000_000) -> String {
        """
        {"tag":"\(tag)","timestamp":\(time),"buildings":[{"data":1000001,"lvl":16},{"data":1000015,"lvl":1,"cnt":5},{"data":1000008,"lvl":20,"timer":7200,"gear_up":1}],"units":[{"data":4000008,"lvl":10,"timer":86400}]\(extra)}
        """
    }
    func account() throws -> Account { try ExportParser.parse(export(), now: now) }
    func database() throws -> Database {
        var db = Database()
        ExportParser.merge(try account(), into: &db)
        return db
    }
    func testParsesNamesLevelsAndHuts() throws {
        let a = try account()
        XCTAssertEqual(a.tag, "#ABC123")
        XCTAssertEqual(a.townHall, 16)
        XCTAssertEqual(a.huts, 5)
        XCTAssertEqual(a.upgrades.count, 2)
        XCTAssertEqual(a.upgrades[0].name, "加农炮")
        XCTAssertEqual(a.upgrades[0].targetLevel, 21)
    }
    func testChineseNamesIncludeBothXBowsAndKeepPoisonSpell() {
        let expected = [
            1000021: "十字连弩", 1000081: "十字连弩", 1000047: "博仔棚屋", 1000065: "小博控制室",
            4000031: "狂暴野蛮人", 4000190: "送葬者大雪怪", 4000195: "野蛮人弓箭手小队",
            26000009: "毒药法术", 26000070: "疯狂蔓生法术", 90000011: "治疗胡须",
            90000060: "反击卡组", 107000008: "滚木手"
        ]
        for (id, name) in expected {
            XCTAssertEqual(ItemNames.chineseName(for: id), name, "data ID \(id)")
        }
    }
    func testGuardianNameReachesCompletionNotification() throws {
        var db = Database()
        let a = try ExportParser.parse("""
        {"tag":"#DEMO","buildings":[],"guardians":[{"data":107000008,"lvl":1,"timer":600}]}
        """, now: now)
        ExportParser.merge(a, into: &db)
        let reminder = try XCTUnwrap(NotificationPlan.next(database: db, now: now).first)
        XCTAssertTrue(reminder.title.contains("滚木手 升级完成"))
        XCTAssertTrue(reminder.body.contains("滚木手 → 2 级"))
    }
    func testGearUpDoesNotMoveBuilderToBuilderBase() throws {
        let item = try account().upgrades[0]
        XCTAssertTrue(item.geared)
        XCTAssertEqual(item.category, .builder)
    }
    func testAllCategories() {
        XCTAssertEqual(ExportParser.classify("units2"), .starlab)
        XCTAssertEqual(ExportParser.classify("heroes2"), .bb)
        XCTAssertEqual(ExportParser.classify("pets"), .pets)
        XCTAssertEqual(ExportParser.classify("guardians"), .builder)
        XCTAssertEqual(ExportParser.classify("unknown"), .other)
        XCTAssertEqual(ExportParser.classify("spells"), .lab)
    }
    func testMillisecondsTimestampAndNormalizedTag() throws {
        let a = try ExportParser.parse(export(tag: "abc123", time: 1_800_000_000_000), now: now)
        XCTAssertEqual(a.lastExport, now)
        XCTAssertEqual(a.tag, "#ABC123")
    }
    func testMissingTimestampUsesCurrentTime() throws {
        let a = try ExportParser.parse("{\"tag\":\"#A\",\"buildings\":[]}", now: now)
        XCTAssertEqual(a.lastExport, now)
    }
    func testInvalidDataIsRejected() {
        for text in ["", "hello", "{", "{\"tag\":\"#A\"}", "{\"tag\":\"# /\",\"buildings\":[]}", "[]"] {
            XCTAssertThrowsError(try ExportParser.parse(text, now: now), text)
        }
        XCTAssertThrowsError(try ExportParser.parse(export(time: now.timeIntervalSince1970 + 3600), now: now))
    }
    func testZeroNegativeAndHugeTimersIgnored() throws {
        let a = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"buildings":[{"data":1,"timer":0},{"data":2,"timer":-1},{"data":3,"timer":1e90},{"data":4,"timer":"30","lvl":"2"}]}
        """, now: now)
        XCTAssertEqual(a.upgrades.count, 1)
        XCTAssertEqual(a.upgrades[0].targetLevel, 3)
    }
    func testIdenticalBuildingsHaveDistinctIdentifiers() throws {
        let a = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"buildings":[{"data":1000008,"lvl":20,"timer":30},{"data":1000008,"lvl":20,"timer":30}]}
        """, now: now)
        XCTAssertEqual(Set(a.upgrades.map(\.id)).count, 2)
    }
    func testDuplicateAndOlderImportsDoNotReplaceData() throws {
        var db = try database()
        let previous = db
        XCTAssertFalse(ExportParser.merge(try account(), into: &db))
        XCTAssertEqual(db, previous)
        XCTAssertFalse(ExportParser.merge(try ExportParser.parse(export(time: now.timeIntervalSince1970 - 100), now: now), into: &db))
        XCTAssertEqual(db, previous)
    }
    func testNewSnapshotPreservesNameBuilderCountAndClearsManualBoosts() throws {
        var db = try database()
        db.accounts["#ABC123"]?.name = "我的村庄"
        db.accounts["#ABC123"]?.automaticName = false
        db.accounts["#ABC123"]?.customBuilders = 6
        db.accounts["#ABC123"]?.boosts = [Boost(kind: .builderPotion, start: now, end: now.addingTimeInterval(3600), manual: true)]
        let next = try ExportParser.parse(export(time: now.timeIntervalSince1970 + 60), now: now.addingTimeInterval(60))
        XCTAssertTrue(ExportParser.merge(next, into: &db))
        XCTAssertEqual(db.accounts["#ABC123"]?.name, "我的村庄")
        XCTAssertEqual(db.accounts["#ABC123"]?.customBuilders, 6)
        XCTAssertEqual(db.accounts["#ABC123"]?.boosts.count, 0)
    }
    func testBoostFinishesWithinPotionWindow() throws {
        var a = try account()
        a.boosts = [Boost(kind: .builderPotion, start: now, end: now.addingTimeInterval(3600))]
        BoostEngine.recompute(&a)
        XCTAssertEqual(a.upgrades.first { $0.category == .builder }!.end.timeIntervalSince(now), 720, accuracy: 0.001)
        XCTAssertEqual(a.upgrades.first { $0.category == .lab }!.end.timeIntervalSince(now), 86400, accuracy: 0.001)
    }
    func testPotionEndingFallsBackToNormalSpeed() throws {
        var a = try account()
        a.upgrades[0].rawSeconds = 72000
        a.boosts = [Boost(kind: .builderPotion, start: now, end: now.addingTimeInterval(3600))]
        XCTAssertEqual(BoostEngine.end(of: a.upgrades[0], in: a).timeIntervalSince(now), 39600, accuracy: 0.001)
    }
    func testOverlappingDifferentBoostsAddExtraSpeeds() throws {
        var a = try account()
        a.boosts = [.init(kind: .builderPotion, start: now, end: now.addingTimeInterval(3600)), .init(kind: .builderBite, start: now, end: now.addingTimeInterval(3600))]
        XCTAssertEqual(BoostEngine.end(of: a.upgrades[0], in: a).timeIntervalSince(now), 7200 / 11, accuracy: 0.001)
    }
    func testDelayedManualBoostDoesNotSpeedPastTime() throws {
        var a = try account()
        a.boosts = [.init(kind: .builderPotion, start: now.addingTimeInterval(1800), end: now.addingTimeInterval(5400), manual: true)]
        XCTAssertEqual(BoostEngine.end(of: a.upgrades[0], in: a).timeIntervalSince(now), 2340, accuracy: 0.001)
    }
    func testHelperIsAdditiveAndNotMultipliedByPotion() throws {
        var a = try account()
        a.helpers["apprentice"] = Helper(level: 8)
        a.upgrades[0].helperEnd = now.addingTimeInterval(3600)
        a.boosts = [.init(kind: .builderPotion, start: now, end: now.addingTimeInterval(3600))]
        XCTAssertEqual(BoostEngine.end(of: a.upgrades[0], in: a).timeIntervalSince(now), 400, accuracy: 0.001)
    }
    func testRepeatedPotionExtendsWithoutStackingSpeedAndCanBeUndone() throws {
        var a = try account()
        a.boosts = [.init(kind: .builderPotion, start: now, end: now.addingTimeInterval(3600))]
        BoostEngine.addManual(.builderPotion, seconds: 3600, now: now, to: &a)
        XCTAssertEqual(a.boosts[1].start, now.addingTimeInterval(3600))
        XCTAssertEqual(a.upgrades.first { $0.category == .builder }!.end.timeIntervalSince(now), 720, accuracy: 0.001)
        a.boosts.removeAll { $0.manual }
        XCTAssertEqual(a.boosts.count, 1)
        XCTAssertEqual(a.boosts[0].end, now.addingTimeInterval(3600))
    }
    func testExportBoostsUnknownBoostsAndHelpers() throws {
        let a = try ExportParser.parse(export(",\"boosts\":{\"builder_boost\":120,\"research_potion\":60,\"future_boost\":200},\"helpers\":[{\"data\":93000000,\"lvl\":8,\"helper_cooldown\":3600}]"), now: now)
        XCTAssertEqual(a.boosts.count, 2)
        XCTAssertEqual(a.unknownBoosts["future_boost"], 200)
        XCTAssertEqual(a.helpers["apprentice"]?.level, 8)
        XCTAssertEqual(a.helpers["apprentice"]?.cooldownEnd, now.addingTimeInterval(3600))
    }
    func testGoblinDoesNotConsumeNormalBuilderSlot() throws {
        var a = try account()
        a.upgrades[0].goblin = true
        XCTAssertEqual(a.freeBuilders(at: now), 5)
    }
    func testNotificationInFiveSecondsIsNotDropped() throws {
        var db = try database()
        db.accounts["#ABC123"]?.upgrades[0].end = now.addingTimeInterval(5)
        let plans = NotificationPlan.next(database: db, now: now)
        XCTAssertEqual(plans.count, 2)
        XCTAssertEqual(plans[0].date, now.addingTimeInterval(5))
    }
    func testCompletedUpgradesNeverReschedule() throws {
        var db = try database()
        db.accounts["#ABC123"]?.upgrades[0].end = now
        XCTAssertEqual(NotificationPlan.next(database: db, now: now).count, 1)
    }
    func testSameMinuteDifferentSecondsAreSeparate() throws {
        var db = try database()
        db.accounts["#ABC123"]?.upgrades[0].end = now.addingTimeInterval(10)
        db.accounts["#ABC123"]?.upgrades[1].end = now.addingTimeInterval(20)
        XCTAssertEqual(NotificationPlan.next(database: db, now: now).count, 2)
    }
    func testSameSecondCompletionsAreGrouped() throws {
        var db = try database()
        db.accounts["#ABC123"]?.upgrades[0].end = now.addingTimeInterval(10)
        db.accounts["#ABC123"]?.upgrades[1].end = now.addingTimeInterval(10)
        let plan = NotificationPlan.next(database: db, now: now)
        XCTAssertEqual(plan.count, 1)
        XCTAssertTrue(plan[0].title.contains("2 项"))
        XCTAssertTrue(plan[0].body.contains("5 / 5"))
    }
    func testNotificationLimitPrioritizesEarliestAcrossAccounts() throws {
        var db = try database()
        let prototype = db.accounts["#ABC123"]!
        for index in 0..<80 {
            var a = prototype
            a.tag = "#TAG\(index)"
            a.upgrades = [a.upgrades[0]]
            a.upgrades[0].end = now.addingTimeInterval(Double(index + 1))
            db.accounts[a.tag] = a
        }
        let plan = NotificationPlan.next(database: db, now: now)
        XCTAssertEqual(plan.count, 60)
        XCTAssertEqual(plan.last?.date, now.addingTimeInterval(60))
        XCTAssertEqual(Set(plan.map(\.id)).count, 60)
    }
    func testDisablingNotificationsProducesEmptyPlan() throws {
        var db = try database()
        db.settings.notificationsEnabled = false
        XCTAssertTrue(NotificationPlan.next(database: db, now: now).isEmpty)
    }
    func testRenameUpdatesNotificationContent() throws {
        var db = try database()
        let before = NotificationPlan.next(database: db, now: now)
        db.accounts["#ABC123"]?.name = "新名字"
        let after = NotificationPlan.next(database: db, now: now)
        XCTAssertEqual(before.map(\.id), after.map(\.id))
        XCTAssertNotEqual(before[0].title, after[0].title)
        XCTAssertTrue(after[0].title.hasPrefix("新名字"))
    }
    func testBoostChangesNotificationDeadline() throws {
        var db = try database()
        let before = NotificationPlan.next(database: db, now: now)
        var a = db.accounts["#ABC123"]!
        a.boosts = [.init(kind: .builderPotion, start: now, end: now.addingTimeInterval(3600))]
        BoostEngine.recompute(&a)
        db.accounts[a.tag] = a
        let after = NotificationPlan.next(database: db, now: now)
        XCTAssertNotEqual(before[0].id, after[0].id)
        XCTAssertEqual(after[0].date, now.addingTimeInterval(720))
    }
    func testWarAlertRequiresTrackedClanAndFutureDeadline() throws {
        var db = try database()
        let war = War(clanTag: "#CLAN", type: "cwl", state: "inWar", start: now, end: now.addingTimeInterval(3600), ours: "A", theirs: "B", oursStars: 20, theirsStars: 18, attacksPerMember: 1, members: ["#ABC123": 0])
        db.wars[war.clanTag] = WarCache(fetched: now, war: war, note: "")
        XCTAssertEqual(NotificationPlan.all(database: db, now: now).filter(\.war).count, 0)
        db.accounts["#ABC123"]?.clan = Clan(tag: war.clanTag, name: "A")
        let alerts = NotificationPlan.all(database: db, now: now).filter(\.war)
        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts.first?.title, "部落对战联赛 将在 30 分钟后结束")
        XCTAssertEqual(alerts[0].date, now.addingTimeInterval(1800))
        XCTAssertEqual(NotificationPlan.all(database: db, now: now.addingTimeInterval(1900)).filter(\.war).count, 0)
        db.settings.warAlertMinutes = 0
        XCTAssertEqual(NotificationPlan.all(database: db, now: now).filter(\.war).count, 0)
    }
    func testDatabaseRoundTrip() throws {
        let db = try database()
        XCTAssertEqual(try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(db)), db)
    }
}
