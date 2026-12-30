import ImageIO
import XCTest
@testable import VillageCore

final class UpgradeIconTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testWidgetAndAppUseTheSameResourceDirectory() {
        let app = URL(fileURLWithPath: "/Applications/Renamed.app", isDirectory: true)
        let widget = app.appendingPathComponent("PlugIns/Tracker.appex", isDirectory: true)
        XCTAssertEqual(SharedGroupPlan.applicationBundleURL(for: app), app)
        XCTAssertEqual(SharedGroupPlan.applicationBundleURL(for: widget), app)
    }

    func testBothWidgetsHaveLevelSpecificIconsWithoutADownload() throws {
        let account = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,
         "buildings":[{"data":1000008,"lvl":3,"timer":600},{"data":1000008,"lvl":19,"timer":7200}],
         "buildings2":[{"data":1000044,"lvl":5,"timer":1200}],
         "units":[{"data":4000053,"lvl":8,"timer":10800}]}
        """, now: now)
        var database = Database()
        ExportParser.merge(account, into: &database)
        WidgetAccountSelection.select(account.tag, in: &database)
        let icons = try account.upgrades.map { try XCTUnwrap(UpgradeIcons.thumbnail(for: $0)) }
        XCTAssertEqual(Set(icons).count, 4)
        for identifier in [WidgetAccountSelection.currentID, account.tag] {
            let tag = try XCTUnwrap(WidgetAccountSelection.tag(for: identifier, in: database))
            let village = try XCTUnwrap(database.accounts[tag])
            XCTAssertEqual(village.upgrades.map(UpgradeIcons.key), ["1000008_4", "1000044_6", "1000008_20", "4000053"])
            XCTAssertEqual(village.upgrades.compactMap(UpgradeIcons.thumbnail), icons)
        }
    }

    func testBundledCatalogCoversKnownBuildingAndTrapLevels() throws {
        let file = try XCTUnwrap(Bundle.module.url(forResource: "UpgradeIcons", withExtension: "plist"))
        let icons = try PropertyListDecoder().decode([String: Data].self, from: Data(contentsOf: file))
        for (key, data) in icons {
            let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil), key)
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil), key)
            XCTAssertLessThanOrEqual(max(image.width, image.height), 40, key)
        }
        for (id, levels) in UpgradeDurations.bundled {
            guard let number = Int(id), [1, 12].contains(number / 1_000_000) else { continue }
            for level in levels.keys {
                let key = "\(id)_\(level)"
                XCTAssertNotNil(icons[key], key)
            }
        }
    }

    func testBuildingNamesWithApostrophesMatchTheAssetURLs() throws {
        let account = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"buildings":[{"data":1000015,"lvl":3,"timer":120}],
         "buildings2":[{"data":1000078,"lvl":5,"timer":240}]}
        """, now: now)
        let paths = account.upgrades.compactMap { UpgradeIcons.candidates($0).first?.path }
        XCTAssertEqual(paths, ["/buildings/home-village/builder's_hut/level_4.webp",
                               "/buildings/builder-base/otto's_outpost/level_6.webp"])
        XCTAssertFalse(UpgradeIcons.candidates(account.upgrades[0]).contains { $0.path.hasSuffix("level_3.webp") })
    }

    func testCachedAndBackedOffIconsDoNotBlockALaterVillageOrAPatch() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        var first = try ExportParser.parse("""
        {"tag":"#A","timestamp":1800000000,"buildings":[{"data":1000001,"lvl":19},{"data":1000008,"lvl":3,"timer":600}]}
        """, now: now)
        let second = try ExportParser.parse("""
        {"tag":"#B","timestamp":1800000000,"buildings":[{"data":1000001,"lvl":15},{"data":1000002,"lvl":3,"timer":300},
          {"data":1000002,"lvl":3,"timer":600},{"data":1000009,"lvl":5,"timer":240}]}
        """, now: now)
        let item = try XCTUnwrap(first.upgrades.first)
        first.upgrades = try (1...60).map { level in
            var copy = item
            copy.targetLevel = level
            try Data().write(to: directory.appendingPathComponent("\(UpgradeIcons.key(copy)).png"))
            return copy
        }
        let failure = directory.appendingPathComponent("1000009_6.failed")
        try Data().write(to: failure)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: failure.path)
        var database = Database()
        database.accounts = [first.tag: first, second.tag: second]
        let plan = UpgradeIcons.downloads(in: database, directory: directory, now: now)
        XCTAssertEqual(plan.map { UpgradeIcons.key($0.item) }, ["1000002_4"])
        let patch = UpgradeIcons.downloads(in: database, directory: directory, now: now, forceKeys: ["1000009_6"])
        XCTAssertEqual(patch.map { UpgradeIcons.key($0.item) }, ["1000009_6", "1000002_4"])
        XCTAssertEqual(patch.map(\.force), [true, false])
        let forced = UpgradeIcons.downloads(in: database, directory: directory, now: now, force: true)
        XCTAssertEqual(forced.count, 60)
        XCTAssertEqual(forced.prefix(2).map { UpgradeIcons.key($0.item) }, ["1000009_6", "1000002_4"])
    }
}
