import Foundation

enum SharedStore {
    static var configuredGroupID: String { Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String ?? "group.com.raps.villagetracker" }
    private static func groups(inProfile url: URL?) -> [String] {
        guard let url, let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)), let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return [] }
        return (entitlements["com.apple.security.application-groups"] as? [String] ?? []).filter { !$0.contains("*") }
    }
    private static let applicationBundleURL = SharedGroupPlan.applicationBundleURL(for: Bundle.main.bundleURL)
    private static var applicationBundleIdentifier: String {
        let infoURL = applicationBundleURL.appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return "VillageTracker" }
        return info["CFBundleIdentifier"] as? String ?? "VillageTracker"
    }
    private static var widgetBundleURL: URL? { applicationBundleURL.appendingPathComponent("PlugIns/VillageTrackerWidget.appex") }
    static let profileGroupIDs = groups(inProfile: Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"))
    static var appProfileGroupIDs: [String] { groups(inProfile: applicationBundleURL.appendingPathComponent("embedded.mobileprovision")) }
    static var widgetProfileGroupIDs: [String] { groups(inProfile: widgetBundleURL?.appendingPathComponent("embedded.mobileprovision")) }
    static var mutuallyAuthorizedProfileGroupIDs: [String] {
        let widgetGroups = Set(widgetProfileGroupIDs)
        return appProfileGroupIDs.filter(widgetGroups.contains)
    }
    static var widgetBundleIdentifier: String? {
        guard let url = widgetBundleURL?.appendingPathComponent("Info.plist"), let data = try? Data(contentsOf: url),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return info["CFBundleIdentifier"] as? String
    }
    private static var groupCandidates: [String] {
        SharedGroupPlan.candidates(
            configuredGroupID: configuredGroupID,
            appProfileGroupIDs: appProfileGroupIDs,
            widgetProfileGroupIDs: widgetProfileGroupIDs
        )
    }
    // A failed lookup at launch can succeed after unlocking or returning to the app.
    private static var sharedLocation: (id: String, url: URL)? {
        SharedGroupPlan.location(in: groupCandidates) { id in
            guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) else { return nil }
            return id == configuredGroupID
                ? container
                : container.appendingPathComponent(applicationBundleIdentifier, isDirectory: true)
        }
    }
    static var groupID: String { sharedLocation?.id ?? configuredGroupID }
    static var hasSharedContainer: Bool { sharedLocation != nil }
    private static var localDirectory: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("VillageTracker") }
    static func directory() throws -> URL {
        let base = sharedLocation?.url ?? localDirectory
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
    private static var store: DatabaseStore {
        DatabaseStore(localDirectory: localDirectory, sharedDirectory: sharedLocation?.url)
    }
    static func synchronize() throws -> DatabaseStore.Snapshot {
        try commit { _ in }.snapshot
    }
    static func load() throws -> Database {
        try synchronize().database ?? Database()
    }
    static func commit<T>(_ operation: (inout Database) throws -> T) throws -> (value: T, snapshot: DatabaseStore.Snapshot) {
        hydrateGameDataOverrides()
        let storage = store
        return try storage.update { database in
            let value = try operation(&database)
            UpgradeDurations.fillEstimates(in: &database, directory: storage.sharedDirectory ?? storage.localDirectory,
                                           overrides: GameDataOverrides.current.durations)
            return value
        }
    }
    static func update<T>(_ operation: (inout Database) throws -> T) throws -> T {
        try commit(operation).value
    }
    static func loadShared() throws -> Database {
        let snapshot = try loadWidgetSnapshot()
        return snapshot.source == .shared ? snapshot.database : Database()
    }
    static func loadWidgetSnapshot() throws -> DatabaseStore.WidgetSnapshot {
        guard let location = sharedLocation else {
            throw TrackerError.message("小组件暂时无法读取共享数据。请在应用「设置 → 小组件共享检查」查看连接状态。")
        }
        var snapshot = try DatabaseStore.readForWidget(in: location.url)
        guard !snapshot.database.accounts.isEmpty else { return snapshot }
        hydrateGameDataOverrides()
        // A widget can be requested after an update before the app has reopened.
        UpgradeDurations.fillEstimates(in: &snapshot.database, directory: location.url, overrides: GameDataOverrides.current.durations)
        return snapshot
    }
    private static func placeholderURL(family: Int) -> URL? {
        sharedLocation?.url.appendingPathComponent("widget-placeholder-\(family).txt")
    }
    static func setPlaceholderAccount(_ identifier: String?, family: Int) {
        guard let url = placeholderURL(family: family) else { return }
        guard let identifier else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let data = Data(identifier.utf8)
        guard (try? Data(contentsOf: url)) != data else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    static func placeholderAccount(family: Int) -> String? {
        guard let url = placeholderURL(family: family) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
    static func loadGameDataPatch() -> GameDataPatch? {
        let embedded = GameDataPatch.embedded
        guard let file = try? directory().appendingPathComponent("game-data.json"),
              let data = try? Data(contentsOf: file),
              let stored = GameDataPatchClient.decode(data) else { return embedded }
        return GameDataPatch.installed(stored: stored, embedded: embedded)
    }
    static func saveGameDataPatch(_ patch: GameDataPatch) throws {
        let file = try directory().appendingPathComponent("game-data.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(patch)
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        GameDataOverrides.set(patch)
    }
    static func hydrateGameDataOverrides() {
        if let patch = loadGameDataPatch() {
            GameDataOverrides.set(patch)
        }
    }
    typealias WidgetRead = WidgetTimelineRead
    static func recordWidgetRead(accounts: Int, kind: String? = nil, stage: String? = nil, error: String? = nil,
                                 revision: Data? = nil) {
        if let kind {
            recordActivity(accounts: accounts, kind: kind, stage: stage, error: error, revision: revision, file: "widget-read-\(kind).json")
        }
        recordActivity(accounts: accounts, kind: kind, stage: stage, error: error, revision: revision, file: "widget-read.json")
    }
    static func recordWidgetQuery(accounts: Int, error: String? = nil) {
        let stage = error == nil ? "account-query" : "account-query-error"
        recordActivity(accounts: accounts, kind: "configurable", stage: stage, error: error, file: "widget-query.json")
    }
    private static func recordActivity(accounts: Int, kind: String?, stage: String?, error: String?, revision: Data? = nil, file: String) {
        guard let shared = sharedLocation else { return }
        let status = WidgetRead(date: Date(), groupID: shared.id, accounts: accounts, bundleID: Bundle.main.bundleIdentifier ?? "",
                                kind: kind, stage: stage, error: error, build: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
                                revision: revision)
        if let data = try? JSONEncoder().encode(status) { try? data.write(to: shared.url.appendingPathComponent(file), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }
    static func lastWidgetRead() -> WidgetRead? {
        guard let shared = sharedLocation, let data = try? Data(contentsOf: shared.url.appendingPathComponent("widget-read.json")) else { return nil }
        return try? JSONDecoder().decode(WidgetRead.self, from: data)
    }
    static func lastWidgetRead(kind: String) -> WidgetRead? {
        guard let shared = sharedLocation else { return nil }
        let file = shared.url.appendingPathComponent("widget-read-\(kind).json")
        if let data = try? Data(contentsOf: file), let read = try? JSONDecoder().decode(WidgetRead.self, from: data) {
            return read
        }
        return lastWidgetRead().flatMap { $0.kind == kind ? $0 : nil }
    }
    static func lastWidgetQuery() -> WidgetRead? {
        guard let shared = sharedLocation, let data = try? Data(contentsOf: shared.url.appendingPathComponent("widget-query.json")) else { return nil }
        return try? JSONDecoder().decode(WidgetRead.self, from: data)
    }
}
