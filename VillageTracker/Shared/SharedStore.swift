import Foundation
import Darwin

enum SharedStore {
    static var configuredGroupID: String { Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String ?? "group.com.raps.villagetracker" }
    private static func groups(inProfile url: URL?) -> [String] {
        guard let url, let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)), let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return [] }
        return (entitlements["com.apple.security.application-groups"] as? [String] ?? []).filter { !$0.contains("*") }
    }
    private static var applicationBundleURL: URL {
        let bundleURL = Bundle.main.bundleURL
        return bundleURL.pathExtension == "appex"
            ? bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            : bundleURL
    }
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
    private static let sharedLocation: (id: String, url: URL)? = {
        for id in groupCandidates {
            if let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
                let url = id == configuredGroupID
                    ? container
                    : container.appendingPathComponent(applicationBundleIdentifier, isDirectory: true)
                return (id, url)
            }
        }
        return nil
    }()
    static var groupID: String { sharedLocation?.id ?? configuredGroupID }
    static var hasSharedContainer: Bool { sharedLocation != nil }
    private static var localDirectory: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("VillageTracker") }
    static func directory() throws -> URL {
        let base = sharedLocation?.url ?? localDirectory
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
    static func load() throws -> Database {
        hydrateGameDataOverrides()
        let file = try directory().appendingPathComponent("database.json")
        return try read(file)
    }
    static func loadShared() throws -> Database {
        guard let location = sharedLocation else {
            throw TrackerError.message("小组件暂时无法读取共享数据。请在应用「设置 → 小组件共享检查」查看连接状态。")
        }
        hydrateGameDataOverrides()
        return try read(location.url.appendingPathComponent("database.json"))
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
    private static func read(_ file: URL) throws -> Database {
        guard FileManager.default.fileExists(atPath: file.path) else { return Database() }
        do { return try JSONDecoder().decode(Database.self, from: Data(contentsOf: file)) }
        catch { throw TrackerError.message("无法读取本地数据，已保留原文件。请从备份恢复，避免覆盖已有账号。\n\(error.localizedDescription)") }
    }
    static func migrateLocalAccountsIfNeeded() throws {
        guard let shared = sharedLocation?.url else { return }
        let old = localDirectory.appendingPathComponent("database.json")
        guard FileManager.default.fileExists(atPath: old.path), old != shared.appendingPathComponent("database.json") else { return }
        let local = try read(old)
        let marker = shared.appendingPathComponent("local-migration-complete")
        guard !FileManager.default.fileExists(atPath: marker.path) else { return }
        try update { database in
            if database.accounts.isEmpty { database = local }
            else {
                for (tag, account) in local.accounts where database.accounts[tag] == nil { database.accounts[tag] = account }
            }
        }
        try Data().write(to: marker, options: .atomic)
    }
    struct WidgetRead: Codable {
        var date: Date
        var groupID: String
        var accounts: Int
        var bundleID: String
        var kind: String?
        var stage: String?
        var error: String?
    }
    static func recordWidgetRead(accounts: Int, kind: String? = nil, stage: String? = nil, error: String? = nil) {
        if let kind {
            recordActivity(accounts: accounts, kind: kind, stage: stage, error: error, file: "widget-read-\(kind).json")
        }
        recordActivity(accounts: accounts, kind: kind, stage: stage, error: error, file: "widget-read.json")
    }
    static func recordWidgetQuery(accounts: Int, error: String? = nil) {
        let stage = error == nil ? "account-query" : "account-query-error"
        recordActivity(accounts: accounts, kind: "configurable", stage: stage, error: error, file: "widget-query.json")
    }
    private static func recordActivity(accounts: Int, kind: String?, stage: String?, error: String?, file: String) {
        guard let shared = sharedLocation else { return }
        let status = WidgetRead(date: Date(), groupID: shared.id, accounts: accounts, bundleID: Bundle.main.bundleIdentifier ?? "", kind: kind, stage: stage, error: error)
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
    static func update<T>(_ operation: (inout Database) throws -> T) throws -> T {
        let directory = try directory()
        let descriptor = open(directory.appendingPathComponent("database.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw TrackerError.message("无法锁定数据文件。") }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw TrackerError.message("数据正在写入，请稍后重试。") }
        defer { flock(descriptor, LOCK_UN) }
        var database = try load()
        let result = try operation(&database)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(database)
        let file = directory.appendingPathComponent("database.json")
        if FileManager.default.fileExists(atPath: file.path) {
            try Data(contentsOf: file).write(to: directory.appendingPathComponent("database.backup.json"), options: .atomic)
        }
        try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return result
    }
}
