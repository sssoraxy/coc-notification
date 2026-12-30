import SwiftUI
import WidgetKit
import UserNotifications

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()
    @Published var database = Database()
    @Published private(set) var databaseError: String?
    @Published var notifications = NotificationReport()
    @Published var selectedAccount: String?
    @Published var selectedTab = 0
    @Published var message: String?
    @Published var toast: String?
    @Published var isRefreshing = false
    @Published var isImporting = false
    @Published var syncingTag: String?
    @Published var showImport = false
    @Published var detail: UpgradeSelection?
    @Published var pendingHotUpdate: GameDataPatch?
    @Published var isApplyingHotUpdate = false
    private var requestingPermission = false
    private var toastTask: Task<Void, Never>?
    private var widgetRecoveryTask: Task<Void, Never>?
    private let onlineRefresh = RefreshOperation()
    private let hotUpdateClient = GameDataPatchClient()
    private var lastHotUpdateCheck: Date?
    private var dismissedHotUpdateVersion = 0
    var theme: AppTheme { database.settings.theme }
    var appearance: AppAppearance { database.settings.appAppearance }
    var visibleAccounts: [Account] {
        if let tag = selectedAccount { return database.accounts[tag].map { [$0] } ?? [] }
        return database.orderedAccounts
    }
    private func display(_ loaded: Database?) {
        databaseError = nil
        database = loaded ?? Database()
        selectedAccount = WidgetAccountSelection.tag(for: nil, in: database)
    }
    @discardableResult
    func load() -> DatabaseStore.Snapshot? {
        do {
            let snapshot = try SharedStore.synchronize()
            guard snapshot.database != nil || database.accounts.isEmpty else {
                throw TrackerError.message("暂时找不到村庄数据，已保留上次读取的进度和提醒。")
            }
            display(snapshot.database)
            return snapshot
        } catch {
            if database.accounts.isEmpty, let shared = try? SharedStore.loadShared(), !shared.accounts.isEmpty {
                display(shared)
            }
            databaseError = error.localizedDescription
            return nil
        }
    }
    @discardableResult
    private func commit<T>(_ change: (inout Database) throws -> T) throws -> (value: T, snapshot: DatabaseStore.Snapshot) {
        let result = try SharedStore.commit(change)
        display(result.snapshot.database)
        if result.snapshot.widgetSynced { WidgetTimelineRefresh.reloadAllWidgets() }
        return result
    }
    @discardableResult
    func refreshWidgets(after snapshot: DatabaseStore.Snapshot) -> Task<Void, Never>? {
        widgetRecoveryTask?.cancel()
        widgetRecoveryTask = nil
        let requestedAt = Date()
        if snapshot.widgetSynced { WidgetTimelineRefresh.reloadAllWidgets() }
        guard let database = snapshot.database, !database.accounts.isEmpty else { return nil }
        let task = Task { [weak self] in
            if snapshot.widgetSynced {
                await WidgetTimelineRefresh.restoreConfiguredWidgets(since: requestedAt, database: database)
                return
            }
            // Re-resolve the group and verify what was actually published,
            // not the snapshot from before the container became available.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let retry = self?.load(), retry.widgetSynced,
                  let latest = retry.database else { return }
            let retryAt = Date()
            WidgetTimelineRefresh.reloadAllWidgets()
            await WidgetTimelineRefresh.restoreConfiguredWidgets(since: retryAt, database: latest)
        }
        widgetRecoveryTask = task
        keepRefreshAlive(task)
        return task
    }
    private func keepRefreshAlive(_ task: Task<Void, Never>) {
        // The app may go straight back to the Home Screen after an import.
        // Expiry and normal completion share a single, main-actor end point.
        let app = UIApplication.shared
        var id = UIBackgroundTaskIdentifier.invalid
        @MainActor func finish() {
            guard id != .invalid else { return }
            app.endBackgroundTask(id)
            id = .invalid
        }
        id = app.beginBackgroundTask(withName: "Refresh village widgets") {
            task.cancel()
            finish()
        }
        if id != .invalid {
            Task {
                await task.value
                finish()
            }
        }
    }
    // All import sources, including Shortcuts, publish first and supersede
    // any pending verification of the pre-import timeline.
    func commitImport(_ parsed: Account) throws -> (changed: Bool, refresh: Task<Void, Never>?) {
        let result = try SharedStore.commit { database in
            let changed = ExportParser.merge(parsed, into: &database)
            WidgetAccountSelection.select(parsed.tag, in: &database)
            return changed
        }
        display(result.snapshot.database)
        let refresh = refreshWidgets(after: result.snapshot)
        return (result.value, refresh)
    }
    func activate() async {
        #if DEBUG && targetEnvironment(simulator)
        prepareUITestingIfNeeded()
        if ProcessInfo.processInfo.arguments.contains("--ui-preview") {
            load()
            notifications = previewNotificationReport
            return
        }
        #endif
        guard let snapshot = load() else { return }
        if snapshot.notificationDatabase != nil { refreshWidgets(after: snapshot) }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .notDetermined, !requestingPermission {
            requestingPermission = true
            do { _ = try await NotificationService.shared.requestPermission() }
            catch { message = "无法申请通知权限：\(error.localizedDescription)" }
            requestingPermission = false
        }
        notifications = await NotificationService.shared.synchronize()
        if let error = notifications.error {
            if snapshot.notificationDatabase == nil { databaseError = error }
            else { message = error }
        }
        Task { await checkHotUpdates() }
    }
    func requestNotifications() async {
        do { _ = try await NotificationService.shared.requestPermission() }
        catch { message = error.localizedDescription }
        notifications = await NotificationService.shared.synchronize()
    }
    func importClipboard(for tag: String? = nil) async {
        guard !isImporting else { return }
        guard let text = UIPasteboard.general.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showToast("剪贴板没有文本，请先在游戏中复制数据导出。")
            return
        }
        await importText(text, matchingTag: tag)
    }
    func importText(_ text: String, matchingTag: String? = nil) async {
        guard !isImporting else { return }
        isImporting = true
        syncingTag = matchingTag
        defer { isImporting = false; syncingTag = nil }
        do {
            let parsed = try ExportParser.parse(text, matchingTag: matchingTag)
            let result = try commitImport(parsed)
            showImport = false
            selectedTab = 0
            // Scheduling is deliberately before all network/image work.
            notifications = await NotificationService.shared.synchronize()
            if result.changed {
                if let error = notifications.error { showToast("数据已保存，通知排程失败：\(error)") }
                else if !notifications.allowed { showToast("村庄已同步，请开启系统通知权限以接收提醒。") }
                else { showToast("\(database.accounts[parsed.tag]?.name ?? parsed.name) 已更新 · \(notifications.scheduled) 条提醒") }
                Task { await refreshOnline() }
            } else { showToast("已是当前数据，请在游戏中重新导出以更新。") }
        } catch { showToast(error.localizedDescription) }
    }
    func mutate(_ change: (inout Database) -> Void) async {
        do {
            try commit(change)
            await synchronizeNotifications()
        } catch { message = error.localizedDescription }
    }
    func synchronizeNotifications() async {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-preview") {
            notifications = previewNotificationReport
            return
        }
        #endif
        notifications = await NotificationService.shared.synchronize()
        if let error = notifications.error { message = error }
    }
    func saveAccountName(_ requested: String?, for tag: String) throws -> (name: String, widgetSynced: Bool) {
        let name = requested?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name?.isEmpty != true else { throw TrackerError.message("村庄名称不能为空。") }
        let result = try commit { database in
            guard var account = database.accounts[tag] else { throw TrackerError.message("找不到该村庄，请重新打开账号管理。") }
            account.automaticName = name == nil
            account.name = name ?? account.defaultName
            account.updated = Date()
            database.accounts[tag] = account
            return account.name
        }
        Task { await synchronizeNotifications() }
        return (result.value, result.snapshot.widgetSynced)
    }
    func selectAccount(_ tag: String?) async {
        do {
            try commit { WidgetAccountSelection.select(tag, in: &$0) }
        } catch { message = error.localizedDescription }
    }
    func refreshOnline(force: Bool = false) async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") { return }
        #endif
        let error = await onlineRefresh.run { [self] in
            isRefreshing = true
            defer { isRefreshing = false }
            await checkHotUpdates(force: force)
            try await WarService.shared.refresh(force: force)
            try Task.checkCancellation()
            load()
            notifications = await NotificationService.shared.synchronize()
            try Task.checkCancellation()
            WidgetTimelineRefresh.reloadAllWidgets()
            await ResourceService.refresh(force: force)
            try Task.checkCancellation()
            load()
            WidgetTimelineRefresh.reloadAllWidgets()
        }
        if let error { message = error.localizedDescription }
    }
    func checkHotUpdates(force: Bool = false) async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") { return }
        #endif
        if !force, let lastHotUpdateCheck, Date().timeIntervalSince(lastHotUpdateCheck) < 6 * 3600 { return }
        lastHotUpdateCheck = Date()
        do {
            let remote = try await hotUpdateClient.latest()
            let appliedVersion = SharedStore.loadGameDataPatch()?.version ?? 0
            if remote.version > appliedVersion && (force || remote.version != dismissedHotUpdateVersion) {
                withAnimation(.easeOut(duration: 0.2)) { pendingHotUpdate = remote }
            } else if remote.version <= appliedVersion {
                pendingHotUpdate = nil
            }
        } catch {
            // Keep current data silently when offline or CDN is temporarily unreachable.
        }
    }
    func applyHotUpdate() async {
        guard let patch = pendingHotUpdate, !isApplyingHotUpdate else { return }
        isApplyingHotUpdate = true
        defer { isApplyingHotUpdate = false }
        do {
            try SharedStore.saveGameDataPatch(patch)
            for key in patch.icons.keys {
                AssetCache.removeCachedIcon(for: key)
            }
            var skipStatic = false
            #if DEBUG && targetEnvironment(simulator)
            skipStatic = ProcessInfo.processInfo.arguments.contains("--ui-preview-hot-update")
            #endif
            await ResourceService.refresh(force: false, forceIconKeys: Set(patch.icons.keys), skipRemoteStaticData: skipStatic)
            withAnimation(.easeOut(duration: 0.2)) { pendingHotUpdate = nil }
            load()
            WidgetTimelineRefresh.reloadAllWidgets()
            let note = patch.summary.trimmingCharacters(in: .whitespacesAndNewlines)
            showToast(note.isEmpty ? "游戏资料热更新完成" : "已热更新：\(note)")
        } catch {
            message = "应用热更新失败：\(error.localizedDescription)"
        }
    }
    func dismissHotUpdate() {
        if let patch = pendingHotUpdate {
            dismissedHotUpdateVersion = patch.version
        }
        withAnimation(.easeInOut(duration: 0.2)) { pendingHotUpdate = nil }
    }
    func handle(_ url: URL) {
        if url.isFileURL {
            do {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let text = try String(contentsOf: url, encoding: .utf8)
                Task { await importText(text) }
            } catch { message = error.localizedDescription }
            return
        }
        guard url.scheme?.lowercased() == "rapsvillagetracker" else { return }
        message = nil
        toastTask?.cancel()
        toast = nil
        detail = nil
        showImport = false
        if url == TrackerLink.widgetRecovery {
            guard let snapshot = load() else { message = databaseError; return }
            refreshWidgets(after: snapshot)
            if !snapshot.widgetSynced { showToast("正在重新连接小组件共享容器。") }
            else if !database.accounts.isEmpty { showToast("已同步村庄，正在刷新小组件。") }
            return
        }
        if TrackerLink.importsClipboard(url) {
            selectedTab = 0
            Task { await importClipboard() }
            return
        }
        if url.host == "sharing" { selectedTab = 2; showToast("请打开「小组件共享检查」查看签名状态"); return }
        if url.host == "import" { showImport = true; return }
    }
    func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        toastTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }
    func testNotification(cooldown: Bool = false) async {
        do {
            try await NotificationService.shared.test(cooldown: cooldown)
            showToast("已安排测试，5 秒后送达；可立即锁屏检查。")
            notifications = await NotificationService.shared.synchronize()
        } catch { message = error.localizedDescription }
    }
    func openGame() {
        guard let url = URL(string: "clashofclans://") else { return }
        UIApplication.shared.open(url) { success in
            if !success { Task { @MainActor in self.message = "无法打开游戏，请确认已安装支持此链接的《部落冲突》。" } }
        }
    }
    #if DEBUG && targetEnvironment(simulator)
    private var preparedUITesting = false
    private func prepareUITestingIfNeeded() {
        guard !preparedUITesting else { return }
        preparedUITesting = true
        guard ProcessInfo.processInfo.arguments.contains("--ui-testing") else { return }
        if ProcessInfo.processInfo.arguments.contains("--ui-preview") {
            if ProcessInfo.processInfo.arguments.contains("--keep-preview-data") { return }
            let previewHotUpdate = ProcessInfo.processInfo.arguments.contains("--ui-preview-hot-update")
            if previewHotUpdate {
                GameDataOverrides.reset()
                if let base = try? SharedStore.directory() {
                    try? FileManager.default.removeItem(at: base.appendingPathComponent("game-data.json"))
                    try? FileManager.default.removeItem(at: base.appendingPathComponent("durations.json"))
                }
                AssetCache.removeCachedIcon(for: "1000070_11")
            }
            do { try SharedStore.update { database in
                database = PreviewData.database()
                if previewHotUpdate, var account = database.accounts["#DEMO0001"] {
                    let now = Date()
                    let blacksmith = Upgrade(
                        id: "preview_blacksmith11",
                        dataID: 1000070,
                        level: 10,
                        targetLevel: 11,
                        source: "buildings",
                        category: .builder,
                        rawSeconds: 100_000,
                        end: now.addingTimeInterval(100_000),
                        duration: 100_000,
                        durationEstimated: true
                    )
                    account.upgrades.insert(blacksmith, at: 0)
                    database.accounts["#DEMO0001"] = account
                }
                if let text = ProcessInfo.processInfo.environment["VILLAGE_UI_TEST_PREVIEW_EXPORT"],
                   let account = try? ExportParser.parse(text) {
                    database.accounts = [account.tag: account]
                    database.settings.widgetAccountTag = account.tag
                }
                database.settings.quietHours = QuietHours(isEnabled: true)
                if let value = ProcessInfo.processInfo.environment["VILLAGE_PREVIEW_THEME"], let theme = AppTheme(rawValue: value) {
                    database.settings.theme = theme
                }
                database.settings.appearance = .light
            } }
            catch { message = error.localizedDescription }
            if previewHotUpdate {
                var icons: [String: String] = [:]
                if let iconURL = ProcessInfo.processInfo.environment["VILLAGE_UI_TEST_HOT_ICON_URL"], !iconURL.isEmpty {
                    icons["1000070_11"] = iconURL
                }
                pendingHotUpdate = GameDataPatch(
                    schema: 1,
                    version: 1,
                    summary: "适配 11 级铁匠铺图标与升级时长",
                    durations: ["1000070": ["11": 1_339_200]],
                    icons: icons
                )
            }
            return
        }
        // The UI runner can seed this simulator's clipboard without opening a
        // cross-app paste consent dialog for every fixture. Buttons still read
        // UIPasteboard and use the normal parser, storage and notification flow.
        if let clipboard = ProcessInfo.processInfo.environment["VILLAGE_UI_TEST_CLIPBOARD"] {
            UIPasteboard.general.string = clipboard
        }
        if ProcessInfo.processInfo.arguments.contains("--reset-test-villages") {
            do { try SharedStore.update { $0 = Database() } }
            catch { message = error.localizedDescription }
        }
    }
    private var previewNotificationReport: NotificationReport {
        let plan = NotificationPlan.next(database: database, now: Date())
        return NotificationReport(authorization: .authorized, alertEnabled: true, soundEnabled: true,
                                  scheduled: plan.count, total: plan.count, nextDate: plan.first?.date,
                                  quietHoursActive: database.settings.notificationQuietHours.contains(Date()))
    }
    #endif
}

struct UpgradeSelection: Identifiable {
    var tag: String
    var upgradeID: String
    var simulatedEnd: Date? = nil
    var id: String { tag + upgradeID }
}
