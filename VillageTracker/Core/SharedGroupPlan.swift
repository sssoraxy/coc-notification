import Foundation

enum SharedGroupPlan {
    static func candidates(configuredGroupID: String, appProfileGroupIDs: [String], widgetProfileGroupIDs: [String]) -> [String] {
        let widgetGroups = Set(widgetProfileGroupIDs)
        let mutuallyAuthorizedGroups = appProfileGroupIDs.filter(widgetGroups.contains)
        guard !appProfileGroupIDs.isEmpty || !widgetProfileGroupIDs.isEmpty else { return [configuredGroupID] }
        let suffix = configuredGroupID.replacingOccurrences(of: "group.", with: "")
        let matchingGroups = mutuallyAuthorizedGroups.filter { $0.contains("villagetracker") || $0.hasSuffix(suffix) }
        let relevantGroups = matchingGroups.count == 1 ? matchingGroups : []
        let configuredGroups = mutuallyAuthorizedGroups.contains(configuredGroupID) ? [configuredGroupID] : []
        return unique(configuredGroups + relevantGroups + mutuallyAuthorizedGroups.sorted())
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
