import XCTest
@testable import VillageCore

final class DatabaseStoreTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var local: URL { root.appendingPathComponent("local") }
    private var group: URL { root.appendingPathComponent("group") }
    private var connected: DatabaseStore { DatabaseStore(localDirectory: local, sharedDirectory: group) }
    private var offline: DatabaseStore { DatabaseStore(localDirectory: local, sharedDirectory: nil) }
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func village(tag: String = "#TEST", level: Int = 2, offset: Int = 0) throws -> Account {
        let date = now.addingTimeInterval(TimeInterval(offset))
        return try ExportParser.parse("""
        {"tag":"\(tag)","timestamp":\(Int(date.timeIntervalSince1970)),"buildings":[{"data":1000008,"lvl":\(level),"timer":86400}]}
        """, now: date)
    }

    private func write(_ database: Database, in directory: URL, file: String = "database.json") throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(database).write(to: directory.appendingPathComponent(file))
    }

    func testLateConfiguredReadCannotAcknowledgeReimportOfSameUpgrade() throws {
        func publish(_ seconds: Int, _ offset: Int) throws -> Database {
            let village = try ExportParser.parse("""
            {"tag":"PIN","timestamp":\(1800000000 + offset),"buildings":[{"data":1000008,"lvl":10,"timer":\(seconds)}]}
            """, now: now.addingTimeInterval(Double(offset)))
            let saved = try connected.update { database in
                XCTAssertTrue(ExportParser.merge(village, into: &database))
                WidgetAccountSelection.select(village.tag, in: &database)
            }
            XCTAssertTrue(saved.snapshot.widgetSynced)
            return try XCTUnwrap(saved.snapshot.database)
        }
        let other = try village(tag: "#OTHER", offset: 100)
        _ = try connected.update { $0.accounts[other.tag] = other }
        let first = try publish(10800, 0)
        let before = try DatabaseStore.readForWidget(in: group).database
        let latest = try publish(600, 10)
        let widget = try DatabaseStore.readForWidget(in: group).database
        XCTAssertEqual(first.accounts["#PIN"]?.upgrades.first?.id, latest.accounts["#PIN"]?.upgrades.first?.id)
        for selection in [WidgetAccountSelection.currentID, "#PIN"] {
            let tag = try XCTUnwrap(WidgetAccountSelection.tag(for: selection, in: widget))
            XCTAssertEqual(widget.accounts[tag]?.upgrades.first?.end, now.addingTimeInterval(610))
        }
        // This provider started before the write and finished after it. The
        // account count, build, item ID and newest export across all villages match.
        for selection in ["#PIN", WidgetAccountSelection.currentID, WidgetAccountSelection.allID] {
            var read = WidgetTimelineRead(date: now.addingTimeInterval(12), groupID: "group.test", accounts: 2,
                                          bundleID: "test.widget", kind: "configurable", stage: "timeline", build: "40")
            func confirms(_ database: Database) -> Bool {
                read.confirmsConfiguredTimeline(since: now.addingTimeInterval(10), build: "40", database: database,
                                                cards: [(2, selection)])
            }
            read.revision = WidgetTimelineRead.revision(family: 2, identifier: selection, database: before)
            XCTAssertFalse(confirms(latest))
            read.revision = WidgetTimelineRead.revision(family: 2, identifier: selection, database: widget)
            XCTAssertTrue(confirms(latest))
        }
        let empty = try publish(0, 20)
        XCTAssertEqual(try DatabaseStore.readForWidget(in: group).database.accounts["#PIN"]?.upgrades, [])
        XCTAssertNotEqual(WidgetTimelineRead.revision(family: 2, identifier: "#PIN", database: empty),
                          WidgetTimelineRead.revision(family: 2, identifier: "#PIN", database: latest))
        XCTAssertEqual(empty.accounts[other.tag], other)
    }

    func testRelaunchWithoutGroupKeepsProgressAndRemindersThenPublishesEditsToBothWidgets() throws {
        let first = try village()
        let saved = try connected.update { database in
            ExportParser.merge(first, into: &database)
            WidgetAccountSelection.select(first.tag, in: &database)
        }
        XCTAssertTrue(saved.snapshot.widgetSynced)
        let reopened = try XCTUnwrap(offline.load().database)
        XCTAssertEqual(reopened.accounts[first.tag]?.upgrades.first?.targetLevel, 3)
        XCTAssertEqual(NotificationPlan.next(database: reopened, now: now).count, 1)

        let next = try village(level: 3, offset: 10)
        let edited = try offline.update { database in
            database.accounts[first.tag]?.automaticName = false
            database.accounts[first.tag]?.name = "新村名"
            return ExportParser.merge(next, into: &database)
        }
        XCTAssertTrue(edited.value)
        XCTAssertFalse(edited.snapshot.widgetSynced)
        XCTAssertEqual(try DatabaseStore.read(in: group)?.accounts[first.tag]?.upgrades.first?.targetLevel, 3)
        XCTAssertTrue(try connected.load().widgetSynced)
        let widget = try XCTUnwrap(DatabaseStore.read(in: group))
        for identifier in [nil, WidgetAccountSelection.currentID, first.tag] {
            let tag = try XCTUnwrap(WidgetAccountSelection.tag(for: identifier, in: widget))
            XCTAssertEqual(widget.accounts[tag]?.name, "新村名")
            XCTAssertEqual(widget.accounts[tag]?.upgrades.first?.targetLevel, 4)
        }
        XCTAssertEqual(try offline.load().database, widget)
        XCTAssertTrue(try XCTUnwrap(NotificationPlan.next(database: widget, now: now).first).title.contains("新村名"))
    }

    func testLegacySharedDatabaseSurvivesEmptyLocalFallbackAndShortcutImport() throws {
        let existing = try village()
        var database = Database()
        ExportParser.merge(existing, into: &database)
        database.settings.theme = .royal
        try write(database, in: group)
        try write(Database(), in: local)
        XCTAssertNil(try offline.load().notificationDatabase)

        let second = try village(tag: "#NEXT")
        _ = try connected.update { ExportParser.merge(second, into: &$0) }
        let migrated = try XCTUnwrap(offline.load().database)
        XCTAssertEqual(Set(migrated.accounts.keys), [existing.tag, second.tag])
        XCTAssertEqual(migrated.settings.theme, .royal)
        XCTAssertEqual(try DatabaseStore.read(in: group), migrated)
    }

    func testLegacyMarkerAllowsNewLocalProgressButDoesNotRestoreARemovedVillage() throws {
        let first = try village()
        var shared = Database()
        ExportParser.merge(first, into: &shared)
        shared.accounts[first.tag]?.customBuilders = 5
        shared.accounts[first.tag]?.notificationSettings = AccountNotificationSettings(helperCooldowns: false)
        try write(shared, in: group)
        let marker = group.appendingPathComponent("local-migration-complete")
        try Data().write(to: marker)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: marker.path)
        var previous = Database()
        ExportParser.merge(try village(tag: "#REMOVED", offset: -60), into: &previous)
        ExportParser.merge(try village(level: 3, offset: 20), into: &previous)
        previous.accounts[first.tag]?.name = "本地新名称"
        previous.accounts[first.tag]?.automaticName = false
        try write(previous, in: local)

        let migrated = try XCTUnwrap(connected.load().database)
        XCTAssertNil(migrated.accounts["#REMOVED"])
        XCTAssertEqual(migrated.accounts[first.tag]?.upgrades.first?.targetLevel, 4)
        XCTAssertEqual(migrated.accounts[first.tag]?.name, "本地新名称")
        XCTAssertEqual(migrated.accounts[first.tag]?.customBuilders, 5)
        XCTAssertEqual(migrated.accounts[first.tag]?.notifications.helperCooldowns, false)
        XCTAssertEqual(try DatabaseStore.read(in: group), migrated)
    }

    func testRemovalBeforeFirstConnectionPreservesOtherSharedAccounts() throws {
        let removed = try village()
        let other = try village(tag: "#OTHER")
        var shared = Database(accounts: [removed.tag: removed, other.tag: other])
        WidgetAccountSelection.select(removed.tag, in: &shared)
        try write(shared, in: group)
        _ = try offline.update { ExportParser.merge(removed, into: &$0) }
        _ = try offline.update { $0.accounts.removeValue(forKey: removed.tag) }
        XCTAssertEqual(try offline.load().notificationDatabase?.accounts.count, 0)
        let merged = try XCTUnwrap(connected.load().database)
        XCTAssertEqual(Set(merged.accounts.keys), [other.tag])
        XCTAssertNil(merged.pendingRemovals)
        XCTAssertNil(merged.settings.widgetAccountTag)
        XCTAssertEqual(try DatabaseStore.read(in: group), merged)
    }

    func testOfflineDeletionWinsOverStaleWidgetAndBackup() throws {
        let account = try village()
        _ = try connected.update { ExportParser.merge(account, into: &$0) }
        _ = try offline.update { $0.accounts.removeAll() }
        XCTAssertEqual(try DatabaseStore.read(in: group)?.accounts.count, 1)
        XCTAssertEqual(try connected.load().database?.accounts.count, 0)
        XCTAssertEqual(try DatabaseStore.read(in: group)?.accounts.count, 0)
        try write(Database(accounts: [account.tag: account]), in: local, file: "database.backup.json")
        XCTAssertEqual(try offline.load().database?.accounts.count, 0)
    }

    func testFailedWidgetWriteIsRetriedWithoutRollingBackTheApp() throws {
        let account = try village()
        _ = try connected.update { ExportParser.merge(account, into: &$0) }
        let blockedBackup = group.appendingPathComponent("database.backup.json")
        try FileManager.default.removeItem(at: blockedBackup)
        try FileManager.default.createDirectory(at: blockedBackup, withIntermediateDirectories: false)
        let edited = try connected.update { $0.accounts[account.tag]?.name = "新名字" }
        XCTAssertFalse(edited.snapshot.widgetSynced)
        XCTAssertEqual(try offline.load().database?.accounts[account.tag]?.name, "新名字")
        XCTAssertEqual(try DatabaseStore.read(in: group)?.accounts[account.tag]?.name, account.name)
        try FileManager.default.removeItem(at: blockedBackup)
        XCTAssertTrue(try connected.load().widgetSynced)
        XCTAssertEqual(try DatabaseStore.read(in: group)?.accounts[account.tag]?.name, "新名字")
    }

    func testMissingAndUnreadableFilesDoNotProduceAnEmptySavedDatabase() throws {
        XCTAssertNil(try offline.load().database)
        _ = try connected.update { $0.accounts["#MISSING"]?.clanChecked = now }
        XCTAssertNil(try DatabaseStore.read(in: local))
        XCTAssertNil(try DatabaseStore.read(in: group))
        let file = local.appendingPathComponent("database.json")
        let invalid = Data("{".utf8)
        try invalid.write(to: file)
        XCTAssertThrowsError(try connected.update { $0.settings.theme = .royal })
        XCTAssertEqual(try Data(contentsOf: file), invalid)
        XCTAssertNil(try DatabaseStore.read(in: group))
    }

    func testUsesBackupOnlyWhenThePrimaryFilesAreMissing() throws {
        let account = try village()
        try write(Database(accounts: [account.tag: account]), in: group, file: "database.backup.json")
        let recovered = try XCTUnwrap(connected.load().database)
        XCTAssertEqual(recovered.accounts[account.tag], account)
        XCTAssertEqual(try offline.load().database, recovered)
        XCTAssertEqual(try DatabaseStore.read(in: group), recovered)
    }

    func testWidgetReadsBackupDuringUpgradeThenFollowsRepublishedDataWithoutWriting() throws {
        let pinned = try village(tag: "#PINNED")
        let current = try village(tag: "#CURRENT")
        _ = try connected.update { ExportParser.merge(pinned, into: &$0) }
        XCTAssertEqual(try DatabaseStore.read(in: group, file: "database.backup.json")?.accounts[pinned.tag], pinned)
        _ = try connected.update { database in
            ExportParser.merge(current, into: &database)
            WidgetAccountSelection.select(current.tag, in: &database)
            database.accounts[pinned.tag]?.name = "改名后"
        }
        let primary = group.appendingPathComponent("database.json")
        try FileManager.default.removeItem(at: primary)
        let interim = try DatabaseStore.readForWidget(in: group)
        XCTAssertEqual(interim.source, .backup)
        XCTAssertEqual(interim.database.accounts[pinned.tag]?.name, "改名后")
        XCTAssertTrue(WidgetAccountSelection.canDisplayFallback(for: current.tag, in: interim.database))
        XCTAssertEqual(try DatabaseStore.read(in: local, file: "database.backup.json")?.accounts, [pinned.tag: pinned])
        XCTAssertFalse(FileManager.default.fileExists(atPath: primary.path))

        XCTAssertTrue(try connected.load().widgetSynced)
        let restored = try DatabaseStore.readForWidget(in: group)
        XCTAssertEqual(restored.source, .shared)
        XCTAssertEqual(restored.database.accounts[pinned.tag]?.name, "改名后")
        XCTAssertEqual(WidgetAccountSelection.tag(for: pinned.tag, in: restored.database), pinned.tag)
        XCTAssertEqual(WidgetAccountSelection.tag(for: nil, in: restored.database), current.tag)
    }

    func testUnchangedUpgradeBackfillsMissingAndOutdatedWidgetMirrors() throws {
        let account = try village()
        let database = Database(version: 2, accounts: [account.tag: account])
        try write(database, in: local)
        try write(database, in: group)
        let file = "database.backup.json"
        XCTAssertTrue(try connected.load().widgetSynced)
        XCTAssertEqual(try DatabaseStore.read(in: group, file: file), database)
        try write(Database(version: 2), in: group, file: file)
        XCTAssertTrue(try connected.load().widgetSynced)
        XCTAssertEqual(try DatabaseStore.read(in: group, file: file), database)
    }

    func testBothPrimariesMissingUsesLatestMirrorUnlessAnOfflineDeletionIsNewer() throws {
        let first = try village()
        let second = try village(tag: "#NEW")
        _ = try connected.update { $0.accounts[first.tag] = first }
        _ = try connected.update { $0.accounts[second.tag] = second }
        let sharedPrimary = group.appendingPathComponent("database.json")
        let localPrimary = local.appendingPathComponent("database.json")
        let mirror = group.appendingPathComponent("database.backup.json")
        try FileManager.default.setAttributes([.modificationDate: Date.distantPast], ofItemAtPath: local.appendingPathComponent("database.backup.json").path)
        try FileManager.default.removeItem(at: localPrimary)
        try FileManager.default.removeItem(at: sharedPrimary)
        XCTAssertEqual(try connected.load().database?.accounts.count, 2)

        try FileManager.default.setAttributes([.modificationDate: Date.distantPast], ofItemAtPath: mirror.path)
        _ = try offline.update { $0.accounts.removeValue(forKey: first.tag) }
        try FileManager.default.removeItem(at: sharedPrimary)
        try FileManager.default.removeItem(at: localPrimary)
        XCTAssertEqual(try connected.load().database?.accounts, [second.tag: second])
        try FileManager.default.removeItem(at: sharedPrimary)
        XCTAssertEqual(try DatabaseStore.readForWidget(in: group).database.accounts, [second.tag: second])
    }

    func testOnlyMalformedSharedJSONIsPreservedAndRepairedUsingAuthoritativeLocalCopy() throws {
        let account = try village()
        _ = try connected.update { $0.accounts[account.tag] = account }
        let file = group.appendingPathComponent("database.json")
        let unknown = Data(#"{"unknown":true}"#.utf8)
        try unknown.write(to: file)
        XCTAssertFalse(try connected.load().widgetSynced)
        XCTAssertEqual(try Data(contentsOf: file), unknown)

        let invalid = Data("{".utf8)
        try invalid.write(to: file)
        XCTAssertTrue(try connected.load().widgetSynced)
        XCTAssertEqual(try DatabaseStore.readForWidget(in: group).database.accounts[account.tag], account)
        let files = try FileManager.default.contentsOfDirectory(at: group, includingPropertiesForKeys: nil)
        let archive = try XCTUnwrap(files.first { $0.lastPathComponent.hasPrefix("database.corrupt-") })
        XCTAssertEqual(try Data(contentsOf: archive), invalid)
    }

    func testWidgetDistinguishesMissingSharedFileFromAnExplicitDeletion() throws {
        XCTAssertEqual(try DatabaseStore.readForWidget(in: group).source, .missing)
        let account = try village()
        let legacy = Database(accounts: [account.tag: account])
        try write(legacy, in: group, file: "database.backup.json")
        XCTAssertEqual(try DatabaseStore.readForWidget(in: group).source, .missing)
        try write(Database(), in: group)
        XCTAssertEqual(try DatabaseStore.readForWidget(in: group).source, .missing)
        _ = try connected.update { $0.accounts[account.tag] = account }
        _ = try connected.update { $0.accounts.removeAll() }
        let deleted = try DatabaseStore.readForWidget(in: group)
        XCTAssertEqual(deleted.source, .shared)
        XCTAssertTrue(deleted.database.accounts.isEmpty)
        try FileManager.default.removeItem(at: group.appendingPathComponent("database.json"))
        XCTAssertTrue(try DatabaseStore.readForWidget(in: group).database.accounts.isEmpty)

        try write(Database(version: 2, accounts: legacy.accounts), in: group, file: "database.backup.json")
        try write(deleted.database, in: group)
        XCTAssertTrue(try DatabaseStore.readForWidget(in: group).database.accounts.isEmpty)
    }

    func testConcurrentUpdatesUseTheSameLockWithOrWithoutSharing() throws {
        let account = try village()
        _ = try connected.update { ExportParser.merge(account, into: &$0) }
        let stores = [connected, offline]
        DispatchQueue.concurrentPerform(iterations: 12) { index in
            do {
                _ = try stores[index % 2].update { $0.settings.warAlertMinutes += 1 }
            } catch { XCTFail(error.localizedDescription) }
        }
        let database = try XCTUnwrap(connected.load().database)
        XCTAssertEqual(database.settings.warAlertMinutes, Settings().warAlertMinutes + 12)
        XCTAssertEqual(try DatabaseStore.read(in: group), database)
    }
}
