import SwiftUI
import WidgetKit
import UserNotifications

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()
    @Published var database = Database()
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
    private var requestingPermission = false
    private var toastTask: Task<Void, Never>?
    private let onlineRefresh = RefreshOperation()
    var theme: AppTheme { database.settings.theme }
    var appearance: AppAppearance { database.settings.appAppearance }
    var visibleAccounts: [Account] {
        if let tag = selectedAccount { return database.accounts[tag].map { [$0] } ?? [] }
        return database.orderedAccounts
    }
    func load() {
        do {
            database = try SharedStore.load()
            selectedAccount = WidgetAccountSelection.tag(for: nil, in: database)
        }
        catch { message = error.localizedDescription }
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
        do { try SharedStore.migrateLocalAccountsIfNeeded() }
        catch { message = error.localizedDescription }
        load()
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .notDetermined, !requestingPermission {
            requestingPermission = true
            do { _ = try await NotificationService.shared.requestPermission() }
            catch { message = "无法申请通知权限：\(error.localizedDescription)" }
            requestingPermission = false
        }
        notifications = await NotificationService.shared.synchronize()
        if let error = notifications.error { message = error }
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
            let changed = try SharedStore.update { database in
                let changed = ExportParser.merge(parsed, into: &database)
                WidgetAccountSelection.select(parsed.tag, in: &database)
                return changed
            }
            load()
            selectedAccount = parsed.tag
            showImport = false
            selectedTab = 0
            // The shared snapshot is saved; don't delay widget reload behind notifications.
            WidgetCenter.shared.reloadAllTimelines()
            // Scheduling is deliberately before all network/image work.
            notifications = await NotificationService.shared.synchronize()
            if changed {
                if let error = notifications.error { showToast("数据已保存，通知排程失败：\(error)") }
                else if !notifications.allowed { showToast("村庄已同步，请开启系统通知权限以接收提醒。") }
                else { showToast("\(database.accounts[parsed.tag]?.name ?? parsed.name) 已更新 · \(notifications.scheduled) 条提醒") }
                Task { await refreshOnline() }
            } else { showToast("已是当前数据，请在游戏中重新导出以更新。") }
        } catch { showToast(error.localizedDescription) }
    }
    func mutate(_ change: (inout Database) -> Void) async {
        do {
            try SharedStore.update(change)
            load()
            #if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--ui-preview") { notifications = previewNotificationReport }
            else { notifications = await NotificationService.shared.synchronize() }
            #else
            notifications = await NotificationService.shared.synchronize()
            #endif
            WidgetCenter.shared.reloadAllTimelines()
            if let error = notifications.error { message = error }
        } catch { message = error.localizedDescription }
    }
    func selectAccount(_ tag: String?) async {
        selectedAccount = tag
        do {
            try SharedStore.update { WidgetAccountSelection.select(tag, in: &$0) }
            load()
            WidgetCenter.shared.reloadAllTimelines()
        } catch { message = error.localizedDescription }
    }
    func refreshOnline(force: Bool = false) async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") { return }
        #endif
        let error = await onlineRefresh.run { [self] in
            isRefreshing = true
            defer { isRefreshing = false }
            try await WarService.shared.refresh(force: force)
            try Task.checkCancellation()
            load()
            notifications = await NotificationService.shared.synchronize()
            try Task.checkCancellation()
            WidgetCenter.shared.reloadAllTimelines()
            await ResourceService.refresh(force: force)
            try Task.checkCancellation()
            load()
            WidgetCenter.shared.reloadAllTimelines()
        }
        if let error { message = error.localizedDescription }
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
            do { try SharedStore.update { database in
                database = PreviewData.database()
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
