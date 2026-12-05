import XCTest
@testable import VillageCore

final class ImportAndAppearanceTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testOldSettingsDefaultToSystemAppearance() throws {
        let data = Data("{\"theme\":\"elixir\",\"progress\":\"bars\",\"notificationsEnabled\":true,\"warAlertMinutes\":30,\"confirmImport\":true}".utf8)
        let settings = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(settings.appAppearance, .system)
        XCTAssertEqual(Settings().appAppearance, .system)
    }
    func testAppearancePersistsWithoutChangingWidgetThemeOrNotifications() throws {
        var database = Database()
        database.settings.appearance = .dark
        database.settings.theme = .royal
        let restored = try JSONDecoder().decode(Database.self, from: JSONEncoder().encode(database))
        XCTAssertEqual(restored.settings.appAppearance, .dark)
        XCTAssertEqual(restored.settings.theme, .royal)
        XCTAssertTrue(restored.settings.notificationsEnabled)
    }
    func testMatchingVillageAcceptsNormalizedTag() throws {
        let account = try ExportParser.parse("{\"tag\":\"abc123\",\"timestamp\":1800000000,\"buildings\":[]}", now: now, matchingTag: "#ABC123")
        XCTAssertEqual(account.tag, "#ABC123")
    }
    func testSyncRejectsAnotherVillageBeforeDatabaseCanChange() throws {
        var database = Database()
        let original = try ExportParser.parse("{\"tag\":\"#A\",\"timestamp\":1800000000,\"buildings\":[]}", now: now)
        ExportParser.merge(original, into: &database)
        let before = database
        XCTAssertThrowsError(try ExportParser.parse("{\"tag\":\"#B\",\"timestamp\":1800000000,\"buildings\":[]}", now: now, matchingTag: "#A")) { error in
            XCTAssertTrue(error.localizedDescription.contains("#B"))
            XCTAssertTrue(error.localizedDescription.contains("#A"))
        }
        XCTAssertEqual(database, before)
    }
    func testNewVillageImportCanUseAnotherTag() throws {
        let account = try ExportParser.parse("{\"tag\":\"#B\",\"timestamp\":1800000000,\"buildings\":[]}", now: now)
        XCTAssertEqual(account.tag, "#B")
    }
}
