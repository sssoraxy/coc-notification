import XCTest
@testable import VillageCore

final class SharedGroupPlanTests: XCTestCase {
    private let configuredGroup = "group.com.raps.villagetracker"

    func testUsesOnlyGroupsAuthorizedByBothBundles() {
        let candidates = SharedGroupPlan.candidates(
            configuredGroupID: configuredGroup,
            appProfileGroupIDs: ["group.company.villagetracker"],
            widgetProfileGroupIDs: ["group.company.villagetracker"]
        )

        XCTAssertEqual(candidates, ["group.company.villagetracker"])
    }

    func testDoesNotAdoptAGroupGrantedToOnlyOneBundle() {
        let candidates = SharedGroupPlan.candidates(
            configuredGroupID: configuredGroup,
            appProfileGroupIDs: ["group.company.villagetracker"],
            widgetProfileGroupIDs: ["group.company.widget"]
        )

        XCTAssertEqual(candidates, [])
    }

    func testUsesStableOrderWhenMultipleUnrelatedGroupsAreShared() {
        let candidates = SharedGroupPlan.candidates(
            configuredGroupID: configuredGroup,
            appProfileGroupIDs: ["group.company.alpha", "group.company.beta"],
            widgetProfileGroupIDs: ["group.company.alpha", "group.company.beta"]
        )

        XCTAssertEqual(candidates, ["group.company.alpha", "group.company.beta"])
    }

    func testUsesStableOrderWhenMultipleBrandMatchingGroupsAreShared() {
        let candidates = SharedGroupPlan.candidates(
            configuredGroupID: configuredGroup,
            appProfileGroupIDs: ["group.company.villagetracker", "group.company.villagetracker.shared"],
            widgetProfileGroupIDs: ["group.company.villagetracker", "group.company.villagetracker.shared"]
        )

        XCTAssertEqual(candidates, ["group.company.villagetracker", "group.company.villagetracker.shared"])
    }

    func testKeepsConfiguredGroupWhenBothProfilesAreAbsent() {
        let candidates = SharedGroupPlan.candidates(
            configuredGroupID: configuredGroup,
            appProfileGroupIDs: [],
            widgetProfileGroupIDs: []
        )

        XCTAssertEqual(candidates, [configuredGroup])
    }

    func testReSigningDoesNotHideTheDatabaseBehindANewEmptyGroup() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let groups = ["group.new", "group.old"]
        let candidates = SharedGroupPlan.candidates(configuredGroupID: configuredGroup,
                                                    appProfileGroupIDs: groups, widgetProfileGroupIDs: groups.reversed())
        func directory(_ id: String) -> URL { root.appendingPathComponent(id) }
        for group in groups { try FileManager.default.createDirectory(at: directory(group), withIntermediateDirectories: true) }
        XCTAssertEqual(SharedGroupPlan.location(in: candidates, directory: directory)?.id, "group.new")
        try Data().write(to: directory("group.old").appendingPathComponent("database.backup.json"))
        XCTAssertEqual(SharedGroupPlan.location(in: candidates, directory: directory)?.id, "group.old")
        try Data().write(to: directory("group.old").appendingPathComponent("database.json"))
        XCTAssertEqual(SharedGroupPlan.location(in: candidates, directory: directory)?.id, "group.old")
        try Data().write(to: directory("group.new").appendingPathComponent("database.json"))
        XCTAssertEqual(SharedGroupPlan.location(in: candidates, directory: directory)?.id, "group.new")
        XCTAssertNil(SharedGroupPlan.location(in: candidates) { _ in nil })
    }
}
