import XCTest
@testable import VillageCore

final class BoostWorkforceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func account(builders: Int = 6, research: Int = 1, goblin: Bool = false) throws -> Account {
        var buildings: [[String: Any]] = [
            ["data": 1000015, "lvl": 1, "cnt": 5],
            ["data": 1000064, "lvl": 1],
        ]
        for index in 0..<builders {
            buildings.append(["data": 1000008, "lvl": 20, "timer": (index + 1) * 60,
                              "goblin": goblin && index == builders - 1 ? 1 : 0])
        }
        let units = (0..<research).map { index in
            ["data": 4000000 + index, "lvl": 10, "timer": (index + 1) * 90,
             "goblin": goblin && index == research - 1 ? 1 : 0]
        }
        let json: [String: Any] = ["tag": "#SIX", "timestamp": now.timeIntervalSince1970,
                                   "buildings": buildings, "units": units]
        let data = try JSONSerialization.data(withJSONObject: json)
        return try ExportParser.parse(String(decoding: data, as: UTF8.self), now: now)
    }
    private func notices(_ account: Account) -> [PlannedNotification] {
        var database = Database()
        database.accounts[account.tag] = account
        return NotificationPlan.all(database: database, now: now)
    }

    func testSixthBuilderIsDetectedAndFirstCompletionFreesOneOfSix() throws {
        let account = try account()
        XCTAssertEqual(account.huts, 5)
        XCTAssertEqual(account.builderCount, 6)
        XCTAssertEqual(account.workSlots(for: .builder, at: now).free, 0)
        let notice = try XCTUnwrap(notices(account).first)
        XCTAssertEqual(notice.date, now.addingTimeInterval(60))
        XCTAssertTrue(notice.body.contains("1 / 6 名建筑工人空闲"))
    }
    func testBobControlIsFallbackAndDoesNotDoubleCountHut() throws {
        for hut in ["", ", {\"data\":1000064,\"lvl\":1}"] {
            let text = """
            {"tag":"#A","timestamp":1800000000,"buildings":[{"data":1000015,"lvl":1,"cnt":5}\(hut)],"buildings2":[{"data":1000065,"lvl":5}]}
            """
            let account = try ExportParser.parse(text, now: now)
            XCTAssertEqual(account.builderCount, 6)
        }
        let locked = try ExportParser.parse("""
        {"tag":"#A","buildings":[{"data":1000015,"lvl":1,"cnt":5}],"buildings2":[{"data":1000065,"lvl":4,"timer":30}]}
        """, now: now)
        XCTAssertEqual(locked.builderCount, 5)
    }
    func testMarkedAndUnmarkedSeventhBuilderKeepCapacityAtCompletion() throws {
        for marked in [false, true] {
            let account = try account(builders: 7, research: 0, goblin: marked)
            let slots = account.workSlots(for: .builder, at: now.addingTimeInterval(60))
            XCTAssertEqual(slots.permanent, 6)
            XCTAssertEqual(slots.extra, 1)
            XCTAssertEqual(slots.free, 1)
            XCTAssertEqual(slots.total, 7)
            XCTAssertTrue(try XCTUnwrap(notices(account).first).body.contains("1 / 7 名建筑工人空闲"))
            XCTAssertEqual(account.workSlots(for: .builder, at: now.addingTimeInterval(500)).total, 7)
        }
    }
    func testGoblinFinishingFirstDoesNotDisappearOrConsumeRegularWorker() throws {
        var account = try account(builders: 7, research: 0, goblin: true)
        let index = try XCTUnwrap(account.upgrades.firstIndex(where: \.goblin))
        account.upgrades[index].end = now.addingTimeInterval(5)
        let notice = try XCTUnwrap(notices(account).first)
        XCTAssertTrue(notice.body.contains("1 / 7 名建筑工人空闲"))
        XCTAssertEqual(account.freeBuilders(at: notice.date), 0)
    }
    func testSecondResearchSlotIsRecognizedWithOrWithoutGoblinMarker() throws {
        for marked in [false, true] {
            let account = try account(builders: 0, research: 2, goblin: marked)
            XCTAssertEqual(account.workSlots(for: .lab, at: now).total, 2)
            XCTAssertTrue(try XCTUnwrap(notices(account).first).body.contains("1 / 2 个研究位空闲"))
        }
    }
    func testSingleKnownGoblinRetainsSeparateCapacity() throws {
        let account = try account(builders: 1, research: 1, goblin: true)
        XCTAssertEqual(account.workSlots(for: .builder, at: now).availability, "6 / 7")
        XCTAssertEqual(account.workSlots(for: .lab, at: now).availability, "1 / 2")
    }
    func testManualIdleEventSlotsAndTurningEventOffAfterJobFinishes() throws {
        var account = try account(builders: 0, research: 0)
        account.extraBuilderSlots = 1
        account.extraResearchSlots = 1
        XCTAssertEqual(account.workSlots(for: .builder, at: now).availability, "7 / 7")
        XCTAssertEqual(account.workSlots(for: .lab, at: now).availability, "2 / 2")
        account = try self.account(builders: 7, research: 0, goblin: true)
        account.extraBuilderSlots = 0
        XCTAssertEqual(account.workSlots(for: .builder, at: now).total, 7)
        XCTAssertEqual(account.workSlots(for: .builder, at: now.addingTimeInterval(500)).total, 6)
    }
    func testNewExportDropsInferredEventSlotsButPreservesManualSettings() throws {
        var database = Database()
        var previous = try account(builders: 7, research: 2)
        ExportParser.merge(previous, into: &database)
        var next = try account(builders: 6, research: 1)
        next.lastExport = now.addingTimeInterval(1)
        ExportParser.merge(next, into: &database)
        XCTAssertEqual(database.accounts[next.tag]?.workSlots(for: .builder, at: now).total, 6)
        XCTAssertEqual(database.accounts[next.tag]?.workSlots(for: .lab, at: now).total, 1)
        previous.extraBuilderSlots = 1
        previous.extraResearchSlots = 1
        database.accounts[previous.tag] = previous
        ExportParser.merge(next, into: &database)
        XCTAssertEqual(database.accounts[next.tag]?.extraBuilderSlots, 1)
        XCTAssertEqual(database.accounts[next.tag]?.extraResearchSlots, 1)
    }
    func testOldDatabaseDecodesWithoutNewWorkforceFields() throws {
        let original = try account()
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        for key in ["bobUnlocked", "extraBuilderSlots", "extraResearchSlots"] { json.removeValue(forKey: key) }
        let old = try JSONDecoder().decode(Account.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.bobUnlocked)
        XCTAssertNil(old.extraBuilderSlots)
        XCTAssertEqual(old.builderCount, 5)
        var database = Database()
        database.accounts[old.tag] = old
        var fresh = original
        fresh.lastExport = now.addingTimeInterval(1)
        ExportParser.merge(fresh, into: &database)
        XCTAssertEqual(database.accounts[old.tag]?.builderCount, 6)
    }
    func testBoostHeadersKeepPotionBeforeFoodAndExpireIndependently() throws {
        var account = try account()
        account.boosts = [
            Boost(kind: .studySoup, start: now, end: now.addingTimeInterval(500)),
            Boost(kind: .builderBite, start: now, end: now.addingTimeInterval(400)),
            Boost(kind: .petPotion, start: now, end: now.addingTimeInterval(300)),
            Boost(kind: .researchPotion, start: now, end: now.addingTimeInterval(200)),
            Boost(kind: .builderPotion, start: now, end: now.addingTimeInterval(100)),
        ]
        XCTAssertEqual(account.activeBoosts(for: .builder, at: now).map(\.title), ["建筑工人药水", "建筑工人大餐"])
        XCTAssertEqual(account.activeBoosts(for: .lab, at: now).map(\.title), ["研究药水", "研究浓汤"])
        XCTAssertEqual(account.activeBoosts(for: .pets, at: now).map(\.title), ["战宠药水"])
        XCTAssertEqual(account.activeBoosts(for: .builder, at: now.addingTimeInterval(100)).map(\.title), ["建筑工人大餐"])
    }
    func testRepeatedPotionHeaderShowsContinuousEndWithoutIncludingFutureGap() throws {
        var account = try account()
        account.boosts = [
            Boost(kind: .builderPotion, start: now.addingTimeInterval(100), end: now.addingTimeInterval(200)),
            Boost(kind: .builderPotion, start: now, end: now.addingTimeInterval(100)),
            Boost(kind: .builderPotion, start: now.addingTimeInterval(400), end: now.addingTimeInterval(500)),
        ]
        XCTAssertEqual(account.activeBoosts(for: .builder, at: now).count, 1)
        XCTAssertEqual(account.activeBoosts(for: .builder, at: now).first?.end, now.addingTimeInterval(200))
        XCTAssertTrue(account.activeBoosts(for: .builder, at: now.addingTimeInterval(200)).isEmpty)
    }
    func testClockTowerBoostAppearsInBothNightCategoriesAndAffectsTheirTimers() throws {
        var account = try ExportParser.parse("""
        {"tag":"#NIGHT","timestamp":1800000000,"buildings":[{"data":1000008,"lvl":20,"timer":7200}],
        "buildings2":[{"data":1000039,"lvl":10},{"data":1000036,"lvl":9,"timer":7200}],
        "units2":[{"data":4000031,"lvl":18,"timer":3600}],
        "boosts":{"clock_tower_boost":600,"clocktower_cooldown":3600}}
        """, now: now)
        BoostEngine.recompute(&account)
        XCTAssertTrue(account.unknownBoosts.isEmpty)
        for category in [UpgradeCategory.bb, .starlab] {
            XCTAssertEqual(account.activeBoosts(for: category, at: now).map(\.title), ["时光钟楼"])
            XCTAssertEqual(account.activeBoosts(for: category, at: now).first?.end, now.addingTimeInterval(600))
            XCTAssertTrue(account.activeBoosts(for: category, at: now.addingTimeInterval(600)).isEmpty)
        }
        XCTAssertEqual(account.upgrades.first { $0.category == .bb }?.end, now.addingTimeInterval(1800))
        XCTAssertEqual(account.upgrades.first { $0.category == .starlab }?.end, now.addingTimeInterval(360))
        XCTAssertEqual(account.upgrades.first { $0.category == .builder }?.end, now.addingTimeInterval(7200))
    }
    func testApprenticeRecurrentSessionsReduceLongBuilderUpgradeForecastAfterReimport() throws {
        let first = try helperExport(timestamp: now, source: "buildings", itemID: 1000008, helperID: 124000000,
                                     helperLevel: 8, remaining: 72 * 3600, activeHelper: 3600, cooldown: 22 * 3600)
        var database = Database()
        XCTAssertTrue(ExportParser.merge(first, into: &database))
        XCTAssertEqual(database.accounts[first.tag]?.upgrades.first?.end, now.addingTimeInterval(48 * 3600))

        let nextTime = now.addingTimeInterval(3600)
        let next = try helperExport(timestamp: nextTime, source: "buildings", itemID: 1000008, helperID: 124000000,
                                    helperLevel: 8, remaining: 63 * 3600, activeHelper: 0, cooldown: 21 * 3600)
        XCTAssertTrue(ExportParser.merge(next, into: &database))
        let upgrade = try XCTUnwrap(database.accounts[next.tag]?.upgrades.first)
        XCTAssertEqual(upgrade.duration, 72 * 3600, accuracy: 0.1)
        XCTAssertEqual(upgrade.end, now.addingTimeInterval(48 * 3600))
        XCTAssertEqual(upgrade.end.timeIntervalSince(nextTime), 47 * 3600, accuracy: 0.1)
    }
    func testAssistantRecurrentSessionsReduceLongResearchUpgradeForecast() throws {
        var account = try helperExport(timestamp: now, source: "units", itemID: 4000008, helperID: 124000001,
                                       helperLevel: 4, remaining: 72 * 3600, activeHelper: 3600, cooldown: 22 * 3600)
        XCTAssertEqual(account.upgrades.first?.category, .lab)
        XCTAssertEqual(account.upgrades.first?.helperEnd, now.addingTimeInterval(3600))
        XCTAssertEqual(account.helpers["assistant"]?.level, 4)
        BoostEngine.recompute(&account)
        XCTAssertEqual(account.upgrades.first?.end, now.addingTimeInterval(60 * 3600))
    }
    func testRecurrentHelperReadyAtExportStartsFromKnownZeroCooldown() throws {
        var account = try helperExport(timestamp: now, source: "buildings", itemID: 1000008, helperID: 124000000,
                                       helperLevel: 8, remaining: 72 * 3600, activeHelper: 0, cooldown: 0)
        BoostEngine.recompute(&account)
        XCTAssertEqual(account.upgrades.first?.end, now.addingTimeInterval(48 * 3600))
    }
    func testOneShotHelperSessionDoesNotScheduleRecurrentBoosts() throws {
        var account = try helperExport(timestamp: now, source: "buildings", itemID: 1000008, helperID: 124000000,
                                       helperLevel: 8, remaining: 72 * 3600, activeHelper: 3600, cooldown: 22 * 3600, recurrent: false)
        XCTAssertEqual(account.upgrades.first?.helperEnd, now.addingTimeInterval(3600))
        XCTAssertEqual(account.helpers["apprentice"]?.level, 8)
        BoostEngine.recompute(&account)
        XCTAssertEqual(account.upgrades.first?.end, now.addingTimeInterval(64 * 3600))
    }
    func testPreviouslyStoredUpgradeWithoutRecurrenceFieldStillDecodes() throws {
        let account = try helperExport(timestamp: now, source: "buildings", itemID: 1000008, helperID: 124000000,
                                       helperLevel: 8, remaining: 72 * 3600, activeHelper: 3600, cooldown: 22 * 3600)
        var stored = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(account)) as? [String: Any])
        var upgrades = try XCTUnwrap(stored["upgrades"] as? [[String: Any]])
        upgrades[0].removeValue(forKey: "helperRecurrent")
        stored["upgrades"] = upgrades
        let oldData = try JSONSerialization.data(withJSONObject: stored)
        let restored = try JSONDecoder().decode(Account.self, from: oldData)
        XCTAssertTrue(restored.upgrades.first?.helperAssigned == true)
        XCTAssertNil(restored.upgrades.first?.helperRecurrent)
    }
    private func helperExport(timestamp: Date, source: String, itemID: Int, helperID: Int, helperLevel: Int,
                              remaining: Double, activeHelper: Double, cooldown: Double, recurrent: Bool = true) throws -> Account {
        let item: [String: Any] = ["data": itemID, "lvl": 1, "timer": remaining,
                                   "helper_timer": activeHelper, "helper_recurrent": recurrent]
        let helper: [String: Any] = ["data": helperID, "lvl": helperLevel, "helper_cooldown": cooldown]
        let root: [String: Any] = ["tag": "#HELPER", "timestamp": timestamp.timeIntervalSince1970,
                                   source: [item], "helpers": [helper]]
        let data = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        return try ExportParser.parse(String(decoding: data, as: UTF8.self), now: timestamp)
    }
    func testWidgetReservesHeightForEveryBoostAndUpdatesAtClockTowerExpiry() throws {
        var account = try self.account()
        account.clockTower = ClockTower(level: 10, boostEnd: now.addingTimeInterval(400))
        account.boosts = [Boost(kind: .builderPotion, start: now.addingTimeInterval(200), end: now.addingTimeInterval(500))]
        let extra: [UpgradeCategory: Double] = [.builder: 22, .lab: 22]
        for height in [40.0, 80, 120, 220, 350] {
            let sections = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: height, sectionExtraHeights: extra)
            let used = sections.reduce(-4.0) { $0 + WidgetListPlan.sectionHeight + Double($1.items.count) * WidgetListPlan.rowHeight + (extra[$1.category] ?? 0) }
            XCTAssertLessThanOrEqual(used, height)
        }
        var database = Database()
        database.accounts[account.tag] = account
        let dates = WidgetTimelineSchedule.dates(database: database, accountTag: account.tag, from: now, dynamicCountdown: true)
        XCTAssertTrue(dates.contains(now.addingTimeInterval(201)))
        XCTAssertTrue(dates.contains(now.addingTimeInterval(401)))
    }
    func testNewBuildingLevelAndUnknownBuildingStillProduceNotifications() throws {
        let account = try ExportParser.parse("""
        {"tag":"#FUTURE","timestamp":1800000000,"buildings":[{"data":1000008,"lvl":99,"timer":30},{"data":1999999,"lvl":42,"timer":60}]}
        """, now: now)
        XCTAssertEqual(account.upgrades.first?.targetLevel, 100)
        XCTAssertEqual(account.upgrades.last?.targetLevel, 43)
        XCTAssertTrue(account.upgrades.last?.name.contains("1999999") == true)
        XCTAssertEqual(notices(account).count, 2)
    }
}
