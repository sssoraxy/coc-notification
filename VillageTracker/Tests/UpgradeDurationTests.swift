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
}
