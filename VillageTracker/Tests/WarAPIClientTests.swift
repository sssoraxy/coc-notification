import XCTest
@testable import VillageCore

final class WarAPIClientTests: XCTestCase {
    let now = ISO8601DateFormatter().date(from: "2026-12-06T07:00:00Z")!
    static let war: [String: Any] = [
        "state": "inWar", "startTime": "20261206T000000.000Z", "endTime": "20261207T000000.000Z",
        "clan": ["tag": "#ENEMY", "name": "对方", "stars": 20],
        "opponent": ["tag": "#CLAN", "name": "我方", "stars": 25,
                     "members": [["tag": "#PLAYER", "attacks": [["stars": 3]]]]]
    ]
    static func payload(_ object: Any, status: Int = 200) throws -> HTTPPayload {
        HTTPPayload(data: try JSONSerialization.data(withJSONObject: object, options: [.fragmentsAllowed]), status: status)
    }
    func testPublicPlayerUsesExactTagWithoutAPIKey() async throws {
        let client = WarAPIClient(http: HTTPSClient { request in
            XCTAssertEqual(request.url?.host, "api.clashk.ing")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            return try Self.payload(["items": [["tag": "#OTHER", "name": "其他"], ["tag": "#PLAYER", "name": "示例", "clan": ["tag": "#CLAN", "name": "示例部落"]]]])
        })
        let player = try await client.player("#PLAYER")
        XCTAssertEqual(player.clan?.tag, "#CLAN")
        XCTAssertEqual(player.name, "示例")
    }
    func testInvalidKeyFallsBackWithoutLeakingKeyToPublicService() async throws {
        let client = WarAPIClient(http: HTTPSClient { request in
            if request.url?.host == "cocproxy.royaleapi.dev" { return try Self.payload(["reason": "accessDenied.invalidIp"], status: 403) }
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            return try Self.payload(["items": [["tag": "#PLAYER", "name": "示例"]]])
        })
        let player = try await client.player("#PLAYER", key: "test-only-key")
        XCTAssertEqual(player.name, "示例")
    }
    func testCwlStoredRoundsWorkWithoutLegacyTLSProxy() async throws {
        let client = WarAPIClient(http: HTTPSClient { request in
            XCTAssertEqual(request.url?.host, "api.clashk.ing")
            if request.url!.path.hasSuffix("/basic") { return try Self.payload(NSNull()) }
            if request.url!.path.hasSuffix("/group") { return try Self.payload(["rounds": [["warTags": ["#0", Self.war]]]]) }
            XCTFail("Unexpected network request")
            throw URLError(.badURL)
        })
        let cache = try await client.war("#CLAN", now: now)
        XCTAssertEqual(cache.war?.type, "cwl")
        XCTAssertEqual(cache.war?.ours, "我方")
        XCTAssertEqual(cache.war?.oursStars, 25)
        XCTAssertEqual(cache.war?.attacksLeft(for: "#PLAYER"), 0)
    }
    func testRegularWarUsesPointerAndDoesNotReverseOwnClan() async throws {
        let client = WarAPIClient(http: HTTPSClient { request in
            if request.url!.path.hasSuffix("/basic") { return try Self.payload(["endTime": "20261207T000000.000Z", "type": "war"]) }
            return try Self.payload(Self.war)
        })
        let cache = try await client.war("#CLAN", now: now)
        XCTAssertEqual(cache.war?.type, "war")
        XCTAssertEqual(cache.war?.attacksLeft(for: "#PLAYER"), 1)
    }
    func testOldWarsAreNotDisplayedAsCurrentAndIncompleteDataThrows() async throws {
        let ended = WarParser.summarize(Self.war, clanTag: "#CLAN", league: false)!
        XCTAssertNil(WarParser.current([ended], now: ended.end))
        let client = WarAPIClient(http: HTTPSClient { _ in try Self.payload(["unexpected": true]) })
        do { _ = try await client.war("#CLAN", now: now); XCTFail("Invalid payload must not clear existing data") }
        catch { }
    }

    func testCancelledPlayerRequestDoesNotRetryOrFallBackToAnotherAPI() async {
        let requests = RequestCounter()
        let client = WarAPIClient(http: HTTPSClient { _ in
            await requests.record()
            throw URLError(.cancelled)
        })
        do {
            _ = try await client.player("#PLAYER", key: UUID().uuidString)
            XCTFail("A cancelled request must end the lookup")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        let count = await requests.count
        XCTAssertEqual(count, 1)
    }

    func testCancelledWarRequestDoesNotQueryOtherSourcesOrClearTheCache() async {
        let requests = RequestCounter()
        let client = WarAPIClient(http: HTTPSClient { _ in
            await requests.record()
            throw CancellationError()
        })
        do {
            _ = try await client.war("#CLAN", now: now)
            XCTFail("Cancellation must propagate rather than returning an empty war cache")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        let count = await requests.count
        XCTAssertEqual(count, 1)
    }

    private actor RequestCounter {
        private(set) var count = 0
        func record() { count += 1 }
    }
}
