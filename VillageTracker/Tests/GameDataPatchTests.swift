import XCTest
@testable import VillageCore

final class GameDataPatchTests: XCTestCase {
    override func tearDown() {
        GameDataOverrides.reset()
        super.tearDown()
    }

    func testPublishedBlacksmithPatchIsBundledForFirstInstall() throws {
        let patch = try XCTUnwrap(GameDataPatch.embedded)
        XCTAssertEqual(patch.version, 1)
        XCTAssertEqual(patch.summary, "适配 11 级铁匠铺图标与升级时长")
        XCTAssertEqual(patch.durations["1000070"]?["11"], 1_339_200)
        XCTAssertEqual(patch.icons["1000070_11"], "icons/1000070_11.png")

        let icon = try XCTUnwrap(Bundle.module.url(forResource: "1000070_11", withExtension: "png", subdirectory: "GameData/icons"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: icon.path))
    }

    func testInstalledPatchUsesNewerStoredUpdateOrEmbeddedVersion() {
        let embedded = GameDataPatch(version: 1, summary: "首次安装资料")
        let stored = GameDataPatch(version: 2, summary: "后续热更新")

        XCTAssertEqual(GameDataPatch.installed(stored: nil, embedded: embedded), embedded)
        XCTAssertEqual(GameDataPatch.installed(stored: stored, embedded: embedded), stored)
        XCTAssertEqual(GameDataPatch.installed(stored: embedded, embedded: nil), embedded)
    }

    func testDecodeAndSelectHighestVersionAcrossEndpoints() async throws {
        let v1 = Data(#"{"schema":1,"version":1,"summary":"旧补丁","durations":{"1000070":{"11":1339200}}}"#.utf8)
        let v2 = Data(#"{"schema":1,"version":2,"summary":"适配 11 级铁匠铺","names_zh":{"1000999":"新建筑"},"names_en":{"1000999":"New Building"},"durations":{"1000070":{"11":1339200}},"icons":{"1000070_11":"icons/1000070_11.png"}}"#.utf8)
        let invalid = Data(#"{"schema":99,"version":999,"summary":"不支持"}"#.utf8)

        let endpoints = [
            URL(string: "https://cdn-a.example/game-data.json")!,
            URL(string: "https://cdn-b.example/game-data.json")!,
            URL(string: "https://cdn-c.example/game-data.json")!
        ]
        let client = GameDataPatchClient(http: HTTPSClient { request in
            if request.url == endpoints[0] { return HTTPPayload(data: v1, status: 200) }
            if request.url == endpoints[1] { return HTTPPayload(data: v2, status: 200) }
            return HTTPPayload(data: invalid, status: 200)
        })

        let patch = try await client.latest(endpoints: endpoints)
        XCTAssertEqual(patch.version, 2)
        XCTAssertEqual(patch.summary, "适配 11 级铁匠铺")
        XCTAssertEqual(patch.durations["1000070"]?["11"], 1_339_200)
        XCTAssertEqual(patch.iconURLs(for: "1000070_11").count, 3)
        XCTAssertTrue(patch.iconURLs(for: "1000070_11")[0].absoluteString.contains("sssoraxy/coc-notification@release-info/icons/1000070_11.png"))
    }

    func testNameAndDurationOverridesApplyToNewBuildingAndBlacksmithLevel11() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var account = try ExportParser.parse("""
        {"tag":"#PATCH","timestamp":1800000000,"buildings":[
          {"data":1000070,"lvl":10,"timer":100000},
          {"data":1000999,"lvl":0,"timer":3600}
        ]}
        """, now: now)

        XCTAssertEqual(account.upgrades.first { $0.dataID == 1000070 }?.name, "铁匠铺")
        XCTAssertEqual(account.upgrades.first { $0.dataID == 1000999 }?.name, "建筑与英雄 #1000999")

        let patch = GameDataPatch(
            schema: 1,
            version: 1,
            summary: "适配 11 级铁匠铺",
            namesZh: ["1000999": "测试新建筑"],
            namesEn: ["1000999": "Test Building"],
            durations: ["1000070": ["11": 1_339_200]]
        )
        GameDataOverrides.set(patch)

        XCTAssertEqual(account.upgrades.first { $0.dataID == 1000999 }?.name, "测试新建筑")
        XCTAssertEqual(ItemNames.englishName(for: 1000999), "Test Building")

        let clashKingBase: UpgradeDurations.Table = ["1000070": ["10": 864_000]]
        let merged = UpgradeDurations.merge(base: clashKingBase, override: patch.durations)
        UpgradeDurations.apply(merged, to: &account)

        let blacksmith = try XCTUnwrap(account.upgrades.first { $0.dataID == 1000070 })
        XCTAssertEqual(blacksmith.duration, 1_339_200)
        XCTAssertFalse(blacksmith.durationEstimated)
    }

    func testIconURLsRejectTraversal() {
        let patch = GameDataPatch(schema: 1, version: 1, icons: ["bad": "../secret.png"])
        XCTAssertTrue(patch.iconURLs(for: "bad").isEmpty)
    }
}
