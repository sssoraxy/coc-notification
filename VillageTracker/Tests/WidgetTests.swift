import XCTest
@testable import VillageCore

final class WidgetTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func account(tag: String = "#A", categories: [UpgradeCategory] = [.builder]) -> Account {
        Account(tag: tag, name: tag, lastExport: now, updated: now, upgrades: categories.enumerated().map { index, category in
            Upgrade(id: "item\(index)", dataID: 1000008, level: 20, targetLevel: 21, source: "test", category: category,
                    rawSeconds: Double(index + 1) * 60, end: now.addingTimeInterval(Double(index + 1) * 60), duration: 7200)
        })
    }
    private func database() -> Database {
        var database = Database()
        database.accounts["#A"] = account()
        database.accounts["#B"] = account(tag: "#B")
        return database
    }

    func testCurrentWidgetTracksPersistedSelection() throws {
        var database = database()
        WidgetAccountSelection.select("#B", in: &database)
        let restored = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(database))
        XCTAssertEqual(WidgetAccountSelection.tag(for: nil, in: restored), "#B")
        XCTAssertEqual(WidgetAccountSelection.tag(for: WidgetAccountSelection.currentID, in: restored), "#B")
        XCTAssertEqual(WidgetAccountSelection.tag(for: "#A", in: restored), "#A")
        XCTAssertNil(WidgetAccountSelection.tag(for: WidgetAccountSelection.allID, in: restored))
    }
    func testAllAccountsAndRemovedAccountFallback() {
        var database = database()
        WidgetAccountSelection.select("#B", in: &database)
        database.accounts.removeValue(forKey: "#B")
        XCTAssertNil(WidgetAccountSelection.tag(for: nil, in: database))
        XCTAssertNil(WidgetAccountSelection.tag(for: "#B", in: database))
        WidgetAccountSelection.select("#MISSING", in: &database)
        XCTAssertNil(database.settings.widgetAccountTag)
        WidgetAccountSelection.select(nil, in: &database)
        XCTAssertNil(WidgetAccountSelection.tag(for: nil, in: database))
    }
    func testOldSettingsDecodeWithoutWidgetSelection() throws {
        let text = """
        {"theme":"elixir","progress":"bars","notificationsEnabled":true,"warAlertMinutes":30,"confirmImport":true}
        """
        let settings = try JSONDecoder().decode(Settings.self, from: Data(text.utf8))
        XCTAssertNil(settings.widgetAccountTag)
        XCTAssertTrue(settings.notificationsEnabled)
    }
    func testChangingWidgetAccountKeepsAllNotificationPlans() {
        var database = database()
        let before = NotificationPlan.next(database: database, now: now)
        WidgetAccountSelection.select("#B", in: &database)
        XCTAssertEqual(NotificationPlan.next(database: database, now: now), before)
    }
    func testDenseLargeWidgetKeepsResearchPetsAndBuilderBase() {
        let account = account(categories: Array(repeating: .builder, count: 9) + [.lab, .pets, .bb, .bb])
        let sections = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 245)
        XCTAssertEqual(sections.map(\.category), [.builder, .lab, .pets, .bb])
        XCTAssertEqual(sections.reduce(0) { $0 + $1.items.count }, 8)
        XCTAssertEqual(sections.first?.total, 9)
        XCTAssertEqual(sections.first?.items.map(\.upgrade.id), ["item0", "item1", "item2", "item3", "item4"])
    }
    func testMeasuredListFitsItsHeightAtDifferentSizes() {
        let account = account(categories: Array(repeating: .builder, count: 9) + [.lab, .pets, .bb, .starlab, .other])
        for height in [32.0, 100, 170, 220, 280, 400] {
            let sections = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: height)
            let rows = sections.reduce(0) { $0 + $1.items.count }
            XCTAssertLessThanOrEqual(rows, 12)
            XCTAssertLessThanOrEqual(Double(rows) * WidgetListPlan.rowHeight + Double(sections.count) * WidgetListPlan.sectionHeight - 4, height)
            XCTAssertTrue(sections.allSatisfy { !$0.items.isEmpty })
        }
    }
    func testSmallBudgetKeepsNearestCategoryAndNoCompletedUpgrades() {
        var account = account(categories: [.builder, .lab, .pets])
        account.upgrades[0].end = now
        let sections = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 36)
        XCTAssertEqual(sections.map(\.category), [.lab])
        XCTAssertEqual(sections.first?.items.first?.upgrade.id, "item1")
        XCTAssertTrue(WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 0).isEmpty)
    }
    func testSameUpgradeIdentifierAcrossAccountsDoesNotDropRows() {
        let sections = WidgetListPlan.sections(accounts: [account(), account(tag: "#B")], at: now, availableHeight: 100)
        XCTAssertEqual(sections.first?.items.count, 2)
        XCTAssertEqual(Set(sections.first?.items.map(\.id) ?? []).count, 2)
    }
    func testExplicitRowCapAndEmptyAccounts() {
        let account = account(categories: Array(repeating: .builder, count: 20))
        let sections = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 500, maximumRows: 5)
        XCTAssertEqual(sections.first?.items.count, 5)
        XCTAssertTrue(WidgetListPlan.sections(accounts: [], at: now, availableHeight: 500).isEmpty)
    }
    func testThemeRowsAndGridColumnsFitTheirMeasuredBudget() {
        let account = account(categories: Array(repeating: .builder, count: 6) + [.lab, .pets, .bb, .starlab])
        for columns in [1, 2] {
            let rowHeight = columns == 2 ? 41.0 : 25.5
            let sectionHeight = columns == 2 ? 13.5 : 16.0
            for height in [70.0, 140, 230, 320] {
                let sections = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: height,
                                                       rowHeight: rowHeight, sectionHeight: sectionHeight, columns: columns)
                let used = sections.reduce(-4.0) { total, section in
                    total + sectionHeight + ceil(Double(section.items.count) / Double(columns)) * rowHeight
                }
                XCTAssertLessThanOrEqual(used, height)
                XCTAssertTrue(sections.allSatisfy { !$0.items.isEmpty })
            }
        }
    }

    func testTimelineKeepsCompletionTransitionsBetweenProgressUpdates() {
        let database = database()
        let dates = WidgetTimelineSchedule.dates(database: database, accountTag: "#A", from: now, dynamicCountdown: true)
        XCTAssertEqual(dates.first, now)
        XCTAssertTrue(dates.contains(now.addingTimeInterval(61)))
        XCTAssertEqual(Set(dates).count, dates.count)
        XCTAssertLessThan(dates.count, 10)
        XCTAssertEqual(dates.last, now.addingTimeInterval(3 * 3600))
    }
    func testTimelineIgnoresOtherAccountsAndPastCompletions() {
        var database = database()
        database.accounts["#A"]!.upgrades[0].end = now.addingTimeInterval(-10)
        database.accounts["#B"]!.upgrades[0].end = now.addingTimeInterval(100)
        let current = WidgetTimelineSchedule.dates(database: database, accountTag: "#A", from: now, dynamicCountdown: true)
        let all = WidgetTimelineSchedule.dates(database: database, accountTag: nil, from: now, dynamicCountdown: true)
        XCTAssertFalse(current.contains(now.addingTimeInterval(101)))
        XCTAssertTrue(all.contains(now.addingTimeInterval(101)))
        XCTAssertTrue(all.allSatisfy { $0 >= now })
    }
    func testActiveUpgradeProgressNeverWaitsHalfAnHourForASnapshot() throws {
        var database = database()
        database.accounts["#A"]!.upgrades[0].end = now.addingTimeInterval(4 * 3600)
        database.accounts["#A"]!.upgrades[0].duration = 8 * 3600
        let dates = WidgetTimelineSchedule.dates(database: database, accountTag: "#A", from: now, dynamicCountdown: true)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(dates.last), now.addingTimeInterval(3600))
        for (earlier, later) in zip(dates, dates.dropFirst()) {
            XCTAssertLessThanOrEqual(later.timeIntervalSince(earlier), 5 * 60)
        }

        let comparisonDate = now.addingTimeInterval(15 * 60)
        let snapshot = try XCTUnwrap(dates.last { $0 <= comparisonDate })
        let item = try XCTUnwrap(database.accounts["#A"]?.upgrades.first)
        XCTAssertEqual(Int(item.progress(at: snapshot) * 100), Int(item.progress(at: comparisonDate) * 100))
    }
    func testFrequentProgressSnapshotsStopAfterTheLastUpgradeCompletes() {
        var database = database()
        database.accounts["#A"]!.upgrades[0].end = now.addingTimeInterval(12 * 60)
        let dates = WidgetTimelineSchedule.dates(database: database, accountTag: "#A", from: now, dynamicCountdown: true)
        XCTAssertTrue(dates.contains(now.addingTimeInterval(5 * 60)))
        XCTAssertTrue(dates.contains(now.addingTimeInterval(10 * 60)))
        XCTAssertTrue(dates.contains(now.addingTimeInterval(12 * 60 + 1)))
        XCTAssertFalse(dates.contains(now.addingTimeInterval(15 * 60)))
        XCTAssertEqual(dates.last, now.addingTimeInterval(3 * 3600))
    }
    func testProgressRefreshesOnlyTrackTheSelectedAccounts() {
        var database = database()
        database.accounts["#A"]!.upgrades[0].end = now.addingTimeInterval(-10)
        database.accounts["#B"]!.upgrades[0].end = now.addingTimeInterval(4 * 3600)
        let current = WidgetTimelineSchedule.dates(database: database, accountTag: "#A", from: now, dynamicCountdown: true)
        let all = WidgetTimelineSchedule.dates(database: database, accountTag: nil, from: now, dynamicCountdown: true)
        XCTAssertFalse(current.contains(now.addingTimeInterval(5 * 60)))
        XCTAssertTrue(all.contains(now.addingTimeInterval(5 * 60)))
        XCTAssertEqual(current.last, now.addingTimeInterval(3 * 3600))
    }
    func testDenseTimelineRetainsNearestCompletionsBeforeReload() {
        var database = Database()
        database.accounts["#A"] = account(categories: Array(repeating: .builder, count: 40))
        let dates = WidgetTimelineSchedule.dates(database: database, accountTag: "#A", from: now, dynamicCountdown: true)
        XCTAssertEqual(dates.count, 16)
        XCTAssertEqual(Set(dates).count, dates.count)
        XCTAssertEqual(dates, dates.sorted())
        let reloadDate = dates.last!
        let completions = database.accounts["#A"]!.upgrades.map { $0.end.addingTimeInterval(1) }
        for completion in completions where completion <= reloadDate {
            XCTAssertTrue(dates.contains(completion), "Do not skip a completion before the next reload")
        }
        let continued = WidgetTimelineSchedule.dates(database: database, accountTag: "#A", from: reloadDate, dynamicCountdown: true)
        XCTAssertTrue(continued.contains(completions.first { $0 > reloadDate }!))
    }
    func testLegacyTimelineStillUpdatesStaticCountdownEachMinute() {
        let dates = WidgetTimelineSchedule.dates(database: Database(), accountTag: nil, from: now, dynamicCountdown: false)
        XCTAssertEqual(dates.count, 60)
        XCTAssertEqual(dates[1], now.addingTimeInterval(60))
    }
}
