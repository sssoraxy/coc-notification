import XCTest
@testable import VillageCore

final class BoostSimulationTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func account() throws -> Account {
        try ExportParser.parse("""
        {"tag":"#SIMULATION","timestamp":1800000000,"buildings":[{"data":1000008,"lvl":20,"timer":72000}],"units":[{"data":4000008,"lvl":10,"timer":86400}],"pets":[{"data":73000009,"lvl":11,"timer":6000}]}
        """, now: now)
    }
    func testOnePotionAndRemovalPreserveOriginalDataAndNotifications() throws {
        let original = try account()
        var db = Database(); db.accounts[original.tag] = original
        let plans = NotificationPlan.next(database: db, now: now)
        var simulation = BoostSimulation(original: original)
        simulation.addPotion(.builderPotion, now: now)
        XCTAssertEqual(simulation.count(of: .builderPotion), 1)
        XCTAssertEqual(simulation.potions[0].end.timeIntervalSince(simulation.potions[0].start), 3600)
        XCTAssertEqual(simulation.preview.upgrades.first { $0.category == .builder }!.end.timeIntervalSince(now), 39600, accuracy: 0.001)
        XCTAssertEqual(simulation.original, original)
        XCTAssertEqual(NotificationPlan.next(database: db, now: now), plans)
        simulation.removePotion(.builderPotion)
        XCTAssertEqual(simulation.preview, original)
        XCTAssertFalse(simulation.isActive)
    }
    func testDelayedAndRepeatedPotionsExtendDurationAndMinusRestoresPreviousResult() throws {
        let original = try account()
        var simulation = BoostSimulation(original: original)
        let start = now.addingTimeInterval(3600)
        simulation.addPotion(.builderPotion, now: start)
        let onePotion = simulation.preview
        simulation.addPotion(.builderPotion, now: start.addingTimeInterval(5))
        XCTAssertEqual(simulation.potions[1].start, now.addingTimeInterval(7200))
        XCTAssertEqual(simulation.count(of: .builderPotion), 2)
        XCTAssertEqual(simulation.preview.upgrades.first { $0.category == .builder }!.end.timeIntervalSince(now), 10440, accuracy: 0.001)
        simulation.removePotion(.builderPotion)
        XCTAssertEqual(simulation.preview, onePotion)
        simulation.removePotion(.builderPotion)
        XCTAssertEqual(simulation.preview, original)
    }
    func testPotionLeavesUnrelatedCachedCompletionTimeUnchanged() throws {
        var original = try account()
        let labIndex = original.upgrades.firstIndex { $0.category == .lab }!
        original.upgrades[labIndex].end = original.upgrades[labIndex].end.addingTimeInterval(2340)
        let lab = original.upgrades[labIndex]
        var simulation = BoostSimulation(original: original)
        simulation.addPotion(.builderPotion, now: now)
        XCTAssertEqual(simulation.preview.upgrades.first { $0.id == lab.id }, lab)
    }
    func testAllThreePotionsUseTheirOwnStartAndCancelIndependently() throws {
        let original = try account()
        var simulation = BoostSimulation(original: original)
        simulation.addPotion(.builderPotion, now: now)
        simulation.addPotion(.researchPotion, now: now.addingTimeInterval(600))
        simulation.addPotion(.petPotion, now: now)
        XCTAssertEqual(simulation.preview.upgrades.first { $0.category == .lab }!.end.timeIntervalSince(now), 4175, accuracy: 0.001)
        XCTAssertEqual(simulation.preview.upgrades.first { $0.category == .pets }!.end.timeIntervalSince(now), 250, accuracy: 0.001)
        simulation.removePotion(.builderPotion)
        XCTAssertEqual(simulation.preview.upgrades.first { $0.category == .builder }, original.upgrades.first { $0.category == .builder })
        XCTAssertEqual(simulation.count(of: .researchPotion), 1)
        XCTAssertEqual(simulation.count(of: .petPotion), 1)
        simulation.removePotion(.researchPotion)
        simulation.removePotion(.petPotion)
        XCTAssertEqual(simulation.preview, original)
    }
    func testRealPotionQueuesSimulationWithoutDoublingSpeed() throws {
        var original = try account()
        original.boosts = [Boost(kind: .builderPotion, start: now, end: now.addingTimeInterval(1800))]
        BoostEngine.recompute(&original)
        var simulation = BoostSimulation(original: original)
        simulation.addPotion(.builderPotion, now: now)
        XCTAssertEqual(simulation.potions[0].start, now.addingTimeInterval(1800))
        XCTAssertEqual(simulation.preview.upgrades.first { $0.category == .builder }!.end.timeIntervalSince(now), 23400, accuracy: 0.001)
        simulation.removePotion(.builderPotion)
        XCTAssertEqual(simulation.preview, original)
    }
    func testNewExportInvalidatesSimulationButPlayerNameChangesDoNot() throws {
        let original = try account()
        let simulation = BoostSimulation(original: original)
        var renamed = original; renamed.gameName = "更新的名称"; renamed.networkError = "暂时离线"
        XCTAssertTrue(simulation.matches(renamed))
        var imported = original; imported.lastExport = now.addingTimeInterval(1)
        XCTAssertFalse(simulation.matches(imported))
        var updated = original; updated.upgrades[0].end = now.addingTimeInterval(1200)
        XCTAssertFalse(simulation.matches(updated))
    }
    func testCompletionTimeUsesLocalCalendarAndTwentyFourHourClock() {
        let date = ISO8601DateFormatter().date(from: "2026-12-07T07:30:00Z")!
        XCTAssertEqual(CompletionTime.text(date, timeZone: TimeZone(secondsFromGMT: 8 * 3600)!), "12-07 15:30")
        XCTAssertEqual(CompletionTime.text(date, timeZone: TimeZone(secondsFromGMT: -8 * 3600)!), "12-06 23:30")
    }
}
