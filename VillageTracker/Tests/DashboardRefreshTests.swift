import XCTest
@testable import VillageCore

final class DashboardRefreshTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func account() -> Account {
        Account(tag: "#DASHBOARD", name: "示例村庄", lastExport: now, updated: now, upgrades: [
            Upgrade(id: "upgrade", dataID: 1000008, level: 1, targetLevel: 2, source: "test",
                    category: .builder, rawSeconds: 10, end: now.addingTimeInterval(10), duration: 3600)
        ])
    }

    func testIdleDashboardUpdatesByMinuteInsteadOfEverySecond() {
        let dates = Array(DashboardRefreshDates(accounts: [], from: now).prefix(4))
        XCTAssertEqual(dates, [0, 60, 120, 180].map { now.addingTimeInterval(Double($0)) })
    }

    func testUpgradeBoostAndCooldownTransitionsStillRefreshImmediately() {
        var account = account()
        account.boosts = [Boost(kind: .builderPotion, start: now.addingTimeInterval(25), end: now.addingTimeInterval(85))]
        account.helpers = ["apprentice": Helper(level: 1, cooldownEnd: now.addingTimeInterval(55))]
        let dates = Array(DashboardRefreshDates(accounts: [account], from: now).prefix(8))
        XCTAssertEqual(dates, [0, 10, 25, 55, 60, 85, 120, 180].map { now.addingTimeInterval(Double($0)) })
        XCTAssertTrue(account.active(at: dates[1]).isEmpty)
        XCTAssertTrue(account.activeBoosts(for: .builder, at: dates[2]).count == 1)
        XCTAssertTrue(account.activeBoosts(for: .builder, at: dates[5]).isEmpty)
    }

    func testClockTowerAndDuplicateTransitionsDoNotCreateDuplicateTicks() {
        var account = account()
        account.clockTower = ClockTower(level: 8, cooldownEnd: now.addingTimeInterval(10), boostEnd: now.addingTimeInterval(30))
        let dates = Array(DashboardRefreshDates(accounts: [account, account], from: now).prefix(5))
        XCTAssertEqual(dates, [0, 10, 30, 60, 120].map { now.addingTimeInterval(Double($0)) })
    }

    func testPastTransitionsAreSkippedAndScheduleKeepsAdvancing() {
        let start = now.addingTimeInterval(86400)
        let dates = Array(DashboardRefreshDates(accounts: [account()], from: start).prefix(200))
        XCTAssertEqual(dates.first, start)
        XCTAssertEqual(dates.last, start.addingTimeInterval(199 * 60))
        XCTAssertEqual(Set(dates).count, dates.count)
    }

    func testWidgetLinkImportsClipboardWithoutAnUpgradeOrAccountTarget() throws {
        let components = try XCTUnwrap(URLComponents(url: TrackerLink.widgetSync, resolvingAgainstBaseURL: false))
        XCTAssertNil(components.query)
        XCTAssertTrue(TrackerLink.importsClipboard(TrackerLink.widgetSync))
        XCTAssertTrue(TrackerLink.importsClipboard(try XCTUnwrap(URL(string: "rapsvillagetracker://account?tag=%23OLD&upgrade=old-upgrade"))))
    }

    func testUnrelatedLinksNeverTriggerClipboardAccess() throws {
        for value in ["https://sync", "rapsvillagetracker://import", "rapsvillagetracker://sharing", "rapsvillagetracker://unknown"] {
            XCTAssertFalse(TrackerLink.importsClipboard(try XCTUnwrap(URL(string: value))))
        }
    }
}
