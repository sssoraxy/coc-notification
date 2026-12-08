import XCTest
@testable import VillageCore

final class ReleaseUpdateTests: XCTestCase {
    func testVersionsUseNumericOrderAndRejectBuildOrPreviewTags() throws {
        XCTAssertGreaterThan(try XCTUnwrap(ReleaseVersion("v1.10.0")), try XCTUnwrap(ReleaseVersion("1.9.9")))
        XCTAssertEqual(ReleaseVersion("v1.5.0"), ReleaseVersion("1.5.0"))
        for invalid in ["1.5", "v1.5.0-build13", "1.5.0+13", "1.5.0-rc.1", "1.5.x", "999999999999999999999.0.0"] {
            XCTAssertNil(ReleaseVersion(invalid))
        }
    }
    func testRejectsPrereleasesAndUnrelatedRepository() {
        for payload in [
            "{\"tag_name\":\"v2.0.0\",\"draft\":false,\"prerelease\":true,\"html_url\":\"https://github.com/sssoraxy/coc-notification/releases/tag/v2.0.0\"}",
            "{\"schema\":1,\"repository\":\"other/repo\",\"tag\":\"v2.0.0\",\"version\":\"2.0.0\"}",
            "{\"schema\":1,\"repository\":\"sssoraxy/coc-notification\",\"tag\":\"v2.0.1\",\"version\":\"2.0.0\"}"
        ] {
            XCTAssertNil(ReleaseUpdateClient.decode(Data(payload.utf8), github: payload.contains("tag_name")))
        }
    }
    func testFailedGitHubUsesMirrorAndStaleMirrorCannotWin() async throws {
        let transport = HTTPSClient { request in
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            if request.url?.host == "api.github.com" { throw URLError(.secureConnectionFailed) }
            let version = request.url?.host == "testingcf.jsdelivr.net" ? "1.4.0" : "1.5.0"
            let body = "{\"schema\":1,\"repository\":\"sssoraxy/coc-notification\",\"tag\":\"v\(version)\",\"version\":\"\(version)\"}"
            return HTTPPayload(data: Data(body.utf8), status: 200)
        }
        let latest = try await ReleaseUpdateClient(http: transport).latest()
        XCTAssertEqual(latest, ReleaseVersion("1.5.0"))
    }
    func testEverySourceFailingDoesNotClaimLatest() async {
        let client = ReleaseUpdateClient(http: HTTPSClient { _ in throw URLError(.notConnectedToInternet) })
        do { _ = try await client.latest(); XCTFail("Offline check must fail") }
        catch { XCTAssertEqual((error as? URLError)?.code, .cannotConnectToHost) }
    }
    func testReleaseSourcesUseMigratedRepositoryAndRejectTheOldFeed() {
        XCTAssertEqual(ReleaseUpdateClient.repository, "sssoraxy/coc-notification")
        XCTAssertTrue(ReleaseUpdateClient.endpoints.allSatisfy { $0.absoluteString.contains("sssoraxy/coc-notification") })
        let oldFeed = "{\"schema\":1,\"repository\":\"example/coc-notification\",\"tag\":\"v1.5.2\",\"version\":\"1.5.2\"}"
        XCTAssertNil(ReleaseUpdateClient.decode(Data(oldFeed.utf8), github: false))
        let release = "{\"tag_name\":\"v1.5.3\",\"draft\":false,\"prerelease\":false,\"html_url\":\"https://github.com/sssoraxy/coc-notification/releases/tag/v1.5.3\"}"
        XCTAssertEqual(ReleaseUpdateClient.decode(Data(release.utf8), github: true), ReleaseVersion("1.5.3"))
    }
    func testKeyIsNeverSentToPublicOrUpdateSources() async throws {
        let http = HTTPSClient { request in
            if request.url?.host == "cocproxy.royaleapi.dev" { XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-only-key") }
            else { XCTAssertNil(request.value(forHTTPHeaderField: "Authorization")) }
            return HTTPPayload(data: Data(), status: 200)
        }
        for host in ["cocproxy.royaleapi.dev", "api.clashk.ing", "api.github.com", "gcore.jsdelivr.net"] {
            _ = try await http.get(URL(string: "https://\(host)/")!, token: "test-only-key")
        }
    }
}
