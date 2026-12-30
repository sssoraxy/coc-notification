import XCTest
@testable import VillageCore

final class UpgradeDurationTests: XCTestCase {
    func testOfflineImportAndDuplicateRecoverBothWidgetsBeforeOnlineRefresh() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let account = try ExportParser.parse("""
        {"tag":"#OFFLINE","timestamp":1800000000,"buildings":[
          {"data":1000108,"lvl":0,"timer":626400}, {"data":1000070,"lvl":10,"timer":669600}
        ],"units":[{"data":4000053,"lvl":8,"timer":496800}]}
        """, now: now)
        var database = Database()
        XCTAssertTrue(ExportParser.merge(account, into: &database))
        WidgetAccountSelection.select(account.tag, in: &database)
        let legacy = database
        let patch = try XCTUnwrap(GameDataPatch.embedded)
        UpgradeDurations.fillEstimates(in: &database, directory: directory, overrides: patch.durations)

        for identifier in [nil, WidgetAccountSelection.currentID, account.tag] {
            let tag = try XCTUnwrap(WidgetAccountSelection.tag(for: identifier, in: database))
            let upgrades = try XCTUnwrap(database.accounts[tag]).upgrades
            XCTAssertEqual(upgrades.map { $0.progressText(at: now) }, ["50%", "50%", "50%"])
            XCTAssertEqual(upgrades.map(\.end), account.upgrades.map(\.end))
            XCTAssertTrue(upgrades.allSatisfy { $0.progress(at: now.addingTimeInterval(300)) > 0.5 })
        }
        XCTAssertEqual(NotificationPlan.next(database: database, now: now), NotificationPlan.next(database: legacy, now: now))

        var repeated = legacy
        XCTAssertFalse(ExportParser.merge(account, into: &repeated))
        UpgradeDurations.fillEstimates(in: &repeated, directory: directory, overrides: patch.durations)
        XCTAssertEqual(repeated, database)
    }

    func testLocalDurationPriorityAndPreviouslyResolvedTotals() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent(UpgradeDurations.cacheFileName)
        let cached: UpgradeDurations.Table = ["1000000": ["4": 10_000], "1000001": ["4": 12_000]]
        try JSONEncoder().encode(cached).write(to: file)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var account = try ExportParser.parse("""
        {"tag":"#TEST","timestamp":1800000000,"buildings":[
          {"data":1000000,"lvl":3,"timer":1000}, {"data":1000001,"lvl":3,"timer":2000},
          {"data":1000000,"lvl":4,"timer":3000}, {"data":1000001,"lvl":4,"timer":4000}
        ]}
        """, now: now)
        account.upgrades[3].duration = 50_000
        account.upgrades[3].durationEstimated = false
        var database = Database(accounts: [account.tag: account])
        UpgradeDurations.fillEstimates(in: &database, directory: directory, overrides: ["1000001": ["4": 15_000]])
        let upgrades = try XCTUnwrap(database.accounts[account.tag]).upgrades
        XCTAssertEqual(upgrades.map(\.duration), [10_000, 15_000, 21_600, 50_000])
        XCTAssertFalse(upgrades.contains(where: \.durationEstimated))

        try Data("incomplete".utf8).write(to: file)
        database.accounts[account.tag] = account
        UpgradeDurations.fillEstimates(in: &database, directory: directory, overrides: [:])
        XCTAssertEqual(database.accounts[account.tag]?.upgrades.first?.duration, 7200)
    }

    func testLongerReimportAndUnknownLevelKeepEstimatesAndShowFractionalProgress() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var database = Database()
        let initial = try ExportParser.parse("""
        {"tag":"#TEST","timestamp":1800000000,"buildings":[{"data":1000000,"lvl":3,"timer":3600}]}
        """, now: now)
        ExportParser.merge(initial, into: &database)
        UpgradeDurations.fillEstimates(in: &database, directory: directory, overrides: [:])
        XCTAssertEqual(database.accounts[initial.tag]?.upgrades.first?.progressText(at: now), "50%")

        let newer = try ExportParser.parse("""
        {"tag":"#TEST","timestamp":1800000060,"buildings":[
          {"data":1000000,"lvl":3,"timer":100000}, {"data":1000001,"lvl":99,"timer":200000}
        ]}
        """, now: now.addingTimeInterval(60))
        ExportParser.merge(newer, into: &database)
        UpgradeDurations.fillEstimates(in: &database, directory: directory, overrides: [:])
        let upgrades = try XCTUnwrap(database.accounts[newer.tag]).upgrades
        XCTAssertTrue(upgrades.allSatisfy(\.durationEstimated))
        XCTAssertEqual(upgrades.map(\.duration), [100_000, 200_000])
        XCTAssertEqual(upgrades.map { $0.progressText(at: newer.lastExport.addingTimeInterval(300)) }, ["<1%", "<1%"])
        XCTAssertEqual(upgrades.first?.progressText(at: newer.lastExport.addingTimeInterval(50_000)), "≈50%")
    }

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
