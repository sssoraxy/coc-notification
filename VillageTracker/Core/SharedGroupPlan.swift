import Foundation

enum SharedGroupPlan {
    static func applicationBundleURL(for bundleURL: URL) -> URL {
        // WidgetKit runs the extension inside <app>.app/PlugIns/<widget>.appex.
        bundleURL.pathExtension == "appex"
            ? bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            : bundleURL
    }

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

    // Re-signing can add an empty group ahead of the one used by the last
    // installation. Keep the candidate order as the tie-breaker.
    static func location(in candidates: [String], directory: (String) -> URL?) -> (id: String, url: URL)? {
        var first: (String, URL)?
        var backup: (String, URL)?
        for id in candidates {
            guard let url = directory(id) else { continue }
            if candidates.count == 1 || FileManager.default.fileExists(atPath: url.appendingPathComponent("database.json").path) {
                return (id, url)
            }
            if first == nil { first = (id, url) }
            if backup == nil, FileManager.default.fileExists(atPath: url.appendingPathComponent("database.backup.json").path) {
                backup = (id, url)
            }
        }
        return backup ?? first
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
