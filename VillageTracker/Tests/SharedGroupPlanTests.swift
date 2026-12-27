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
}
