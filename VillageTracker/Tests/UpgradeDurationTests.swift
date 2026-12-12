import XCTest
@testable import VillageCore

final class UpgradeDurationTests: XCTestCase {
    func testCatalogReadsNewTargetLevelsAndKeepsCompletionTimeUnchanged() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var account = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"buildings":[{"data":1000008,"lvl":99,"timer":60}]}
        """, now: now)
        var table: UpgradeDurations.Table = [:]
        UpgradeDurations.collect(["buildings": [["_id": 1000008, "levels": [
            ["level": 99, "build_time": 1000], ["level": 100, "build_time": 2000]
        ]]]], into: &table)
        UpgradeDurations.apply(table, to: &account)
        XCTAssertEqual(account.upgrades[0].duration, 2000)
        XCTAssertFalse(account.upgrades[0].durationEstimated)
        XCTAssertEqual(account.upgrades[0].end, now.addingTimeInterval(60))
    }
    func testMissingNewLevelNeverBorrowsPreviousLevelsDuration() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var account = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"buildings":[{"data":1000008,"lvl":99,"timer":60}]}
        """, now: now)
        account.upgrades[0].durationEstimated = false
        UpgradeDurations.apply(["1000008": ["99": 1000]], to: &account)
        XCTAssertTrue(account.upgrades[0].durationEstimated)
        XCTAssertEqual(account.upgrades[0].duration, 60)
        XCTAssertEqual(account.upgrades[0].end, now.addingTimeInterval(60))
    }
    func testUpgradeTimeMapsSourceLevelToTargetLevelIncludingMaxLevelPets() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var account = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"pets":[{"data":73000009,"lvl":14,"timer":324000}]}
        """, now: now)
        var table: UpgradeDurations.Table = [:]
        UpgradeDurations.collect(["pets": [["_id": 73000009, "levels": [
            ["level": 13, "upgrade_time": 604800],
            ["level": 14, "upgrade_time": 648000],
            ["level": 15, "upgrade_time": 0]
        ]]]], into: &table)
        UpgradeDurations.apply(table, to: &account)
        XCTAssertEqual(account.upgrades[0].targetLevel, 15)
        XCTAssertEqual(account.upgrades[0].duration, 648000)
        XCTAssertFalse(account.upgrades[0].durationEstimated)
        XCTAssertEqual(account.upgrades[0].progress(at: now), 0.5, accuracy: 0.0001)
    }
    func testBuilderBaseUpgradeTimeAppliesUnlockLevelOffset() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var account = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"buildings2":[],"heroes2":[{"data":28000005,"lvl":34,"timer":216000}]}
        """, now: now)
        var table: UpgradeDurations.Table = [:]
        UpgradeDurations.collect(["heroes": [["_id": 28000005, "levels": [
            ["level": 20, "upgrade_time": 432000],
            ["level": 21, "upgrade_time": 0]
        ]]]], into: &table)
        UpgradeDurations.apply(table, to: &account)
        XCTAssertEqual(account.upgrades[0].targetLevel, 35)
        XCTAssertEqual(account.upgrades[0].duration, 432000)
        XCTAssertFalse(account.upgrades[0].durationEstimated)
    }
    func testChineseServerHelperIDsParseBothApprenticeAndAssistantCooldowns() throws {
        let now = Date(timeIntervalSince1970: 1_797_037_428)
        let account = try ExportParser.parse("""
        {"tag":"#28QYYVQ98","timestamp":1797037428,"buildings":[{"data":1000001,"lvl":15}],"boosts":{"clocktower_cooldown":13980},"helpers":[{"data":124000000,"lvl":5,"helper_cooldown":15409},{"data":124000001,"lvl":1,"helper_cooldown":15409}]}
        """, now: now)
        XCTAssertEqual(account.helpers["apprentice"]?.level, 5)
        XCTAssertEqual(account.helpers["apprentice"]?.cooldownEnd, now.addingTimeInterval(15409))
        XCTAssertEqual(account.helpers["assistant"]?.level, 1)
        XCTAssertEqual(account.helpers["assistant"]?.cooldownEnd, now.addingTimeInterval(15409))
        XCTAssertEqual(account.cooldowns.map(\.kind), [.clockTower, .apprentice, .assistant])
    }
}
