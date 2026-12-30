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
    func testOnlyMatchingConfiguredTimelineCanSuppressTheRetry() throws {
        var db = database()
        WidgetAccountSelection.select("#B", in: &db)
        var read = WidgetTimelineRead(date: now, groupID: "group.test", accounts: 2, bundleID: "test.widget",
                                      kind: "configurable", stage: "timeline", build: "40")
        func confirmed(_ cards: [(Int, String?)] = [(2, "#A")]) -> Bool {
            read.confirmsConfiguredTimeline(since: now, build: "40", database: db, cards: cards)
        }
        // Prior installations did not include a revision in this file.
        read = try JSONDecoder().decode(WidgetTimelineRead.self, from: JSONEncoder().encode(read))
        XCTAssertFalse(confirmed())
        read.revision = WidgetTimelineRead.revision(family: 2, identifier: "#A", database: db)
        XCTAssertTrue(confirmed())
        XCTAssertFalse(confirmed([]))
        XCTAssertFalse(confirmed([(2, nil)]))
        XCTAssertFalse(confirmed([(2, "#B")]))
        XCTAssertFalse(confirmed([(1, "#A")]))
        XCTAssertFalse(confirmed([(2, "#A"), (2, "#B")]))
        XCTAssertFalse(confirmed([(2, WidgetAccountSelection.currentID)]))
        WidgetAccountSelection.select("#A", in: &db)
        XCTAssertTrue(confirmed(), "A pinned widget is independent of the current selection")
        for stage in ["timeline-starting", "snapshot", "placeholder-data", "timeline-backup", "timeline-missing"] {
            read.stage = stage
            XCTAssertFalse(confirmed())
        }
        read.stage = "timeline"
        read.kind = "current"
        XCTAssertFalse(confirmed())
        read.kind = "configurable"
        read.build = "39"
        XCTAssertFalse(confirmed())
        read.build = "40"
        read.date = now.addingTimeInterval(-1)
        XCTAssertFalse(confirmed())
    }
    func testPlaceholderUsesOnlyUnambiguousSelectionsAndNeverGuessesTheCurrentVillage() {
        var database = database()
        WidgetAccountSelection.select("#B", in: &database)
        let hints = WidgetAccountSelection.placeholderAccounts([
            (0, "#A"), (0, "#B"), (1, "#A"), (1, "#A"), (2, "#B"), (2, nil),
            (3, WidgetAccountSelection.allID), (4, WidgetAccountSelection.currentID)
        ])
        XCTAssertEqual(hints, [1: "#A", 3: WidgetAccountSelection.allID, 4: WidgetAccountSelection.currentID])
        XCTAssertFalse(WidgetAccountSelection.canDisplayFallback(for: hints[0], in: database))
        XCTAssertTrue(WidgetAccountSelection.canDisplayFallback(for: hints[1], in: database))
        XCTAssertEqual(WidgetAccountSelection.tag(for: hints[1], in: database), "#A")
        database.accounts.removeValue(forKey: "#A")
        XCTAssertFalse(WidgetAccountSelection.canDisplayFallback(for: hints[1], in: database))
        XCTAssertTrue(WidgetAccountSelection.canDisplayFallback(for: nil, in: database))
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
    func testConfiguredAccountTimelineUsesLatestJSONAndDropsCompletedUpgrades() throws {
        var database = Database()
        let first = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"buildings":[{"data":1000008,"lvl":20,"timer":120}]}
        """, now: now)
        XCTAssertTrue(ExportParser.merge(first, into: &database))

        let refreshed = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000010,"buildings":[{"data":1000008,"lvl":21,"timer":600}]}
        """, now: now.addingTimeInterval(10))
        XCTAssertTrue(ExportParser.merge(refreshed, into: &database))
        let selectedTag = try XCTUnwrap(WidgetAccountSelection.tag(for: "#A", in: database))
        let selectedAccount = try XCTUnwrap(database.accounts[selectedTag])
        XCTAssertEqual(selectedAccount.upgrades.map(\.targetLevel), [22])
        XCTAssertEqual(selectedAccount.upgrades.first?.end, refreshed.lastExport.addingTimeInterval(600))

        let dates = WidgetTimelineSchedule.dates(database: database, accountTag: selectedTag,
                                                 from: refreshed.lastExport, dynamicCountdown: true)
        XCTAssertTrue(dates.contains(refreshed.lastExport.addingTimeInterval(5 * 60)))
        XCTAssertTrue(dates.contains(refreshed.lastExport.addingTimeInterval(601)))

        let completed = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000020,"buildings":[]}
        """, now: now.addingTimeInterval(20))
        XCTAssertTrue(ExportParser.merge(completed, into: &database))
        XCTAssertTrue(WidgetListPlan.items(accounts: [try XCTUnwrap(database.accounts[selectedTag])],
                                           at: completed.lastExport).isEmpty)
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
    func testDenseLargeWidgetReservesResearchAndPetsThenFillsHomeBuilders() {
        let account = account(categories: Array(repeating: .builder, count: 9) + [.lab, .pets, .bb, .bb])
        let sections = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 245)
        XCTAssertEqual(sections.map(\.category), [.builder, .lab, .pets])
        XCTAssertEqual(sections.reduce(0) { $0 + $1.items.count }, 8)
        XCTAssertEqual(sections.first?.total, 9)
        XCTAssertEqual(sections.first?.items.map(\.upgrade.id), ["item0", "item1", "item2", "item3", "item4", "item5"])
    }
    func testSoonerBuilderBaseUpgradesCannotDisplaceHomeVillage() {
        let account = account(categories: [.bb, .starlab, .builder, .builder, .lab, .pets])
        let compact = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 36)
        XCTAssertEqual(compact.map(\.category), [.builder])
        XCTAssertEqual(compact.first?.items.first?.upgrade.id, "item2")

        let large = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 136)
        XCTAssertEqual(large.map(\.category), [.builder, .lab, .pets])
        XCTAssertEqual(large.first?.items.map(\.upgrade.id), ["item2", "item3"])

        let small = WidgetListPlan.items(accounts: [account], at: now).prefix(2)
        XCTAssertEqual(small.map(\.upgrade.id), ["item2", "item3"])
    }
    func testBuilderBaseUsesSpaceAfterHomeVillageAndWhenHomeVillageCompletes() {
        let account = account(categories: [.bb, .starlab, .builder, .lab, .pets])
        let full = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 210)
        XCTAssertEqual(full.map(\.category), [.builder, .lab, .pets, .bb, .starlab])

        var completedHome = account
        for index in 2..<completedHome.upgrades.count { completedHome.upgrades[index].end = now }
        let fallback = WidgetListPlan.sections(accounts: [completedHome], at: now, availableHeight: 80)
        XCTAssertEqual(fallback.map(\.category), [.bb, .starlab])
        XCTAssertEqual(WidgetListPlan.items(accounts: [completedHome], at: now).map(\.upgrade.category), [.bb, .starlab])
    }
    func testNewJSONRestoresHomeVillageAfterBuilderBaseFilledTheWidget() throws {
        var database = Database()
        let original = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,
        "buildings":[{"data":1000008,"lvl":20,"timer":60}],
        "buildings2":[{"data":1000036,"lvl":9,"timer":3600}],
        "units2":[{"data":4000031,"lvl":18,"timer":5400}]}
        """, now: now)
        XCTAssertTrue(ExportParser.merge(original, into: &database))
        let completed = now.addingTimeInterval(61)
        XCTAssertEqual(WidgetListPlan.sections(accounts: database.orderedAccounts, at: completed,
                                               availableHeight: 36).map(\.category), [.bb])
        let importedAt = now.addingTimeInterval(120)
        let fresh = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000120,
        "buildings":[{"data":1000008,"lvl":21,"timer":604800}],
        "buildings2":[{"data":1000036,"lvl":9,"timer":3480}],
        "units2":[{"data":4000031,"lvl":18,"timer":5280}]}
        """, now: importedAt)
        XCTAssertTrue(ExportParser.merge(fresh, into: &database))
        let restored = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(database))
        let replanned = WidgetListPlan.sections(accounts: restored.orderedAccounts, at: importedAt, availableHeight: 36)
        XCTAssertEqual(replanned.map(\.category), [.builder])
        XCTAssertEqual(replanned.first?.items.first?.upgrade.targetLevel, 22)
        XCTAssertEqual(replanned.first?.items.first?.upgrade.end, importedAt.addingTimeInterval(604800))
    }
    func testGridFillsHomeColumnsBeforeAddingBuilderBaseSections() {
        let account = account(categories: [.bb, .starlab, .builder, .builder, .lab, .pets])
        let sections = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 160,
                                               rowHeight: 41, sectionHeight: 13.5, columns: 2)
        XCTAssertEqual(sections.map(\.category), [.builder, .lab, .pets])
        XCTAssertEqual(sections.first?.items.count, 2)
        let capped = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 500,
                                             maximumRows: 3, columns: 2)
        XCTAssertEqual(capped.map(\.category), [.builder, .lab, .pets])
        XCTAssertEqual(capped.flatMap(\.items).count, 3)
    }
    func testMergedAccountsKeepCompletionOrderWithinEachHomeCategory() {
        let first = account(categories: [.bb, .builder, .builder])
        let second = account(tag: "#B", categories: [.builder, .lab])
        let sections = WidgetListPlan.sections(accounts: [first, second], at: now, availableHeight: 400)
        XCTAssertEqual(sections.first?.items.map(\.id), ["#B|item0", "#A|item1", "#A|item2"])
        XCTAssertEqual(sections.map(\.category), [.builder, .lab, .bb])
    }
    func testBoostHeadersInlineWhenTheyFitAndWrapWithoutLosingItems() {
        XCTAssertEqual(WidgetHeaderPlan.rows(width: 300, headingWidth: 40, trailingWidth: 40, itemWidths: []), [[]])
        XCTAssertEqual(WidgetHeaderPlan.rows(width: 300, headingWidth: 40, trailingWidth: 40, itemWidths: [150]), [[0]])
        XCTAssertEqual(WidgetHeaderPlan.rows(width: 300, headingWidth: 40, trailingWidth: 40, itemWidths: [150, 150]), [[0], [1]])
        XCTAssertEqual(WidgetHeaderPlan.rows(width: 210, headingWidth: 40, trailingWidth: 40, itemWidths: [150]), [[], [0]])
        XCTAssertEqual(WidgetHeaderPlan.rows(width: 600, headingWidth: 40, trailingWidth: 40, itemWidths: [150, 150]), [[0, 1]])
        let widths = [500.0, 150, 140, 160, 500]
        let rows = WidgetHeaderPlan.rows(width: 300, headingWidth: 40, trailingWidth: 40, itemWidths: widths)
        XCTAssertEqual(rows, [[], [0], [1, 2], [3], [4]])
        XCTAssertEqual(rows.flatMap { $0 }, Array(widths.indices))
    }
    func testInlineBoostSavingsCanFitAnotherUpgradeWithoutShrinkingRows() {
        let account = account(categories: [.builder, .builder, .lab, .pets])
        let separate = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 136,
            sectionExtraHeights: [.lab: 11.5, .pets: 11.5])
        let inline = WidgetListPlan.sections(accounts: [account], at: now, availableHeight: 136)
        XCTAssertEqual(separate.flatMap(\.items).count, 3)
        XCTAssertEqual(inline.flatMap(\.items).count, 4)
    }
    func testResearchPotionAndSoupStayTogetherBelowTheHeadingEvenOnWideWidgets() {
        for width in [276.0, 314, 600] {
            XCTAssertEqual(WidgetHeaderPlan.rows(width: width, headingWidth: 30, trailingWidth: 40,
                itemWidths: [125, 125], startBelowHeading: true), [[], [0, 1]])
        }
        XCTAssertEqual(WidgetHeaderPlan.rows(width: 314, headingWidth: 30, itemWidths: [], startBelowHeading: true), [[]])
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
    func testSmallBudgetKeepsNextHomeCategoryAndNoCompletedUpgrades() {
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

    func testWidgetRecoveryReloadsWithinFiveMinutesAndStillSchedulesCompletions() {
        for dynamic in [true, false] {
            let dates = WidgetTimelineSchedule.dates(database: database(), accountTag: "#A", from: now,
                                                     dynamicCountdown: dynamic, recovering: true)
            XCTAssertEqual(dates.first, now)
            XCTAssertTrue(dates.contains(now.addingTimeInterval(61)))
            XCTAssertEqual(dates.last, now.addingTimeInterval(300))
            if !dynamic { XCTAssertEqual(dates[1], now.addingTimeInterval(60)) }
        }
        let missing = WidgetTimelineSchedule.dates(database: Database(), accountTag: nil, from: now,
                                                   dynamicCountdown: true, recovering: true)
        XCTAssertEqual(missing, [now, now.addingTimeInterval(300)])
        XCTAssertFalse(TrackerLink.importsClipboard(TrackerLink.widgetRecovery))
    }

    func testConfiguredTimelinesRequestFreshDataBeforeTheLongSnapshotBatchEnds() {
        let lastEntry = now.addingTimeInterval(3 * 3600)
        XCTAssertEqual(WidgetTimelineSchedule.reloadDate(from: now, lastEntry: lastEntry, configurable: true),
                       now.addingTimeInterval(1800))
        XCTAssertEqual(WidgetTimelineSchedule.reloadDate(from: now, lastEntry: lastEntry, configurable: false), lastEntry)
        for seconds in [60, 300] {
            let earlier = now.addingTimeInterval(Double(seconds))
            XCTAssertEqual(WidgetTimelineSchedule.reloadDate(from: now, lastEntry: earlier, configurable: true), earlier)
        }
    }
}
