import Foundation
import UserNotifications
import UIKit

struct NotificationReport {
    var authorization: UNAuthorizationStatus = .notDetermined
    var alertEnabled = false
    var soundEnabled = false
    var scheduled = 0
    var total = 0
    var nextDate: Date?
    var error: String?
    var quietHoursActive = false
    var allowed: Bool { authorization == .authorized || authorization == .provisional || authorization == .ephemeral }
    var title: String {
        switch authorization {
        case .notDetermined: return "请开启升级完成通知"
        case .denied: return "系统通知权限未开启"
        case .provisional: return "通知以静默方式送达"
        default: return alertEnabled ? "升级完成通知已开启" : "通知横幅未开启"
        }
    }
}

@MainActor
final class NotificationService {
    static let shared = NotificationService()
    static let transientIdentifiers: Set<String> = ["tracker-test", "tracker-cooldown-test", "tracker-import"]
    private let center = UNUserNotificationCenter.current()
    private var previous: Task<NotificationReport, Never>?

    func requestPermission() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }
    // Calls from imports, app activation and Shortcuts are serialized. Every pass reads
    // the newest committed database, so an older import cannot overwrite new timers.
    func synchronize() async -> NotificationReport {
        let prior = previous
        let task = Task { @MainActor in
            if let prior { _ = await prior.value }
            return await self.reconcile()
        }
        previous = task
        return await task.value
    }
    private func reconcile() async -> NotificationReport {
        var report = NotificationReport()
        let settings = await center.notificationSettings()
        report.authorization = settings.authorizationStatus
        report.alertEnabled = settings.alertSetting == .enabled
        report.soundEnabled = settings.soundSetting == .enabled
        do {
            guard let database = try SharedStore.synchronize().notificationDatabase else {
                let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(NotificationPlan.prefix) }
                report.scheduled = pending.count
                if !pending.isEmpty {
                    report.error = "暂时找不到村庄数据，已保留已有提醒。请到「设置 → 小组件共享检查」同步账号。"
                }
                return report
            }
            let now = Date()
            let quietHours = database.settings.notificationQuietHours
            report.quietHoursActive = quietHours.contains(now)
            let full = NotificationPlan.all(database: database, now: now)
            report.total = full.count
            var pending = await center.pendingNotificationRequests()
            let want = Array(full.prefix(NotificationPlan.limit))
            let ids = Set(want.map(\.id))
            let stale = pending.filter { request in
                let owned = request.identifier.hasPrefix(NotificationPlan.prefix) || Self.transientIdentifiers.contains(request.identifier)
                if owned, let fireDate = (request.content.userInfo["fireTime"] as? Double).map(Date.init(timeIntervalSince1970:))
                    ?? (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                    ?? (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate(),
                   quietHours.contains(fireDate) || (quietHours.contains(now) && fireDate <= now) { return true }
                guard request.identifier.hasPrefix(NotificationPlan.prefix), !ids.contains(request.identifier) else { return false }
                // Preserve a request already due only if the corresponding upgrade is
                // still present with the same deadline. Changed/deleted accounts cancel it.
                if database.settings.notificationsEnabled,
                   let fire = request.content.userInfo["fireTime"] as? Double,
                   fire <= now.timeIntervalSince1970, fire > now.timeIntervalSince1970 - 300,
                   NotificationPlan.stillValid(request.identifier, fireTime: fire, database: database) { return false }
                return true
            }.map(\.identifier)
            center.removePendingNotificationRequests(withIdentifiers: stale)
            pending.removeAll { stale.contains($0.identifier) }
            guard report.allowed else { return report }
            let lookup = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })
            for item in want {
                guard !quietHours.contains(max(item.date, Date().addingTimeInterval(1))) else { continue }
                if let existing = lookup[item.id],
                   existing.content.title == item.title, existing.content.body == item.body,
                   let fire = existing.content.userInfo["fireTime"] as? Double,
                   abs(fire - item.date.timeIntervalSince1970) < 0.1 { continue }
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = .default
                content.threadIdentifier = item.war ? "village.war" : item.accountTag
                content.categoryIdentifier = item.cooldowns.isEmpty ? "UPGRADE_COMPLETE" : "COOLDOWN_READY"
                content.userInfo = ["tag": item.accountTag, "upgrade": item.upgradeID ?? "", "fireTime": item.date.timeIntervalSince1970]
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.date)
                components.timeZone = calendar.timeZone
                let trigger: UNNotificationTrigger
                if item.date.timeIntervalSinceNow < 1 {
                    trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
                } else {
                    trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                }
                do { try await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)) }
                catch { report.error = "有提醒未能排程：\(error.localizedDescription)" }
            }
            let actual = await center.pendingNotificationRequests()
            let ours = actual.filter { $0.identifier.hasPrefix(NotificationPlan.prefix) }
            report.scheduled = ours.count
            report.nextDate = ours.compactMap { ($0.content.userInfo["fireTime"] as? Double).map(Date.init(timeIntervalSince1970:)) }.filter { $0 > now }.min()
        } catch { report.error = error.localizedDescription }
        return report
    }

    func test(cooldown: Bool = false) async throws {
        let database = try SharedStore.load()
        let quietHours = database.settings.notificationQuietHours
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined { _ = try await requestPermission() }
        let current = await center.notificationSettings()
        guard [.authorized, .provisional, .ephemeral].contains(current.authorizationStatus) else {
            throw TrackerError.message("请先在系统设置中允许「COC小助手」发送通知。")
        }
        let fireDate = Date().addingTimeInterval(5)
        guard !quietHours.contains(fireDate) else {
            throw TrackerError.message("测试时间位于免打扰时段（\(quietHours.timeRangeText)），不会发送通知。可在免打扰结束后测试，或暂时关闭免打扰。")
        }
        let content = UNMutableNotificationContent()
        content.title = cooldown ? "冷却完成通知测试 ⏱" : "升级完成通知测试 🔨"
        content.body = cooldown ? "这是冷却提醒测试。\(CooldownKind.clockTower.title)、\(CooldownKind.apprentice.title)和\(CooldownKind.assistant.title)就绪时，会使用同样的系统通知提醒。" : "系统通知已送达。导入村庄后，升级完成时将使用同样的方式提醒你。"
        content.sound = .default
        content.categoryIdentifier = cooldown ? "COOLDOWN_READY" : "UPGRADE_COMPLETE"
        content.userInfo = ["fireTime": fireDate.timeIntervalSince1970]
        try await center.add(UNNotificationRequest(identifier: cooldown ? "tracker-cooldown-test" : "tracker-test", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
    }

    func confirmImport(name: String, count: Int) async {
        guard let database = try? SharedStore.load(), database.settings.notificationsEnabled, database.settings.confirmImport else { return }
        let settings = await center.notificationSettings()
        guard [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus) else { return }
        let fireDate = Date().addingTimeInterval(1)
        guard !database.settings.notificationQuietHours.contains(fireDate) else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(name) 已同步"
        content.body = "\(count) 项升级进行中，完成提醒已更新。"
        content.userInfo = ["fireTime": fireDate.timeIntervalSince1970]
        try? await center.add(UNNotificationRequest(identifier: "tracker-import", content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if let database = try? SharedStore.load(), database.settings.notificationQuietHours.contains(Date()) {
            completionHandler([])
            return
        }
        completionHandler([.banner, .list, .sound])
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let tag = response.notification.request.content.userInfo["tag"] as? String
        Task { @MainActor in
            if response.actionIdentifier == "OPEN_GAME", let url = URL(string: "clashofclans://") {
                _ = await UIApplication.shared.open(url)
            } else if let tag {
                await AppModel.shared.selectAccount(tag)
                AppModel.shared.selectedTab = 0
            }
            completionHandler()
        }
    }
}
