import SwiftUI
import UserNotifications
import BackgroundTasks
import WidgetKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    private let notificationDelegate = NotificationDelegate()
    static var refreshID: String { (Bundle.main.bundleIdentifier ?? "com.raps.villagetracker") + ".refresh" }
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = notificationDelegate
        let action = UNNotificationAction(identifier: "OPEN_GAME", title: "打开部落冲突", options: .foreground)
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "UPGRADE_COMPLETE", actions: [action], intentIdentifiers: []),
            UNNotificationCategory(identifier: "COOLDOWN_READY", actions: [action], intentIdentifiers: [])
        ])
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshID, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            let work = Task { @MainActor in
                Self.scheduleBackgroundRefresh()
                _ = await NotificationService.shared.synchronize()
                do {
                    try Task.checkCancellation()
                    try await WarService.shared.refresh()
                    try Task.checkCancellation()
                    _ = await NotificationService.shared.synchronize()
                    WidgetCenter.shared.reloadAllTimelines()
                    task.setTaskCompleted(success: true)
                } catch { task.setTaskCompleted(success: false) }
            }
            task.expirationHandler = { work.cancel() }
        }
        return true
    }
    func applicationSignificantTimeChange(_ application: UIApplication) {
        Task { @MainActor in
            AppModel.shared.notifications = await NotificationService.shared.synchronize()
        }
    }
    static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshID)
        request.earliestBeginDate = Date().addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}

@main
struct VillageTrackerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel.shared
    @Environment(\.scenePhase) private var scenePhase
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(model).preferredColorScheme(model.appearance.colorScheme)
                .tint(AppPalette.accent)
                .task { await model.activate(); await model.refreshOnline() }
                .onOpenURL { model.handle($0) }
                .onChange(of: scenePhase) { _, phase in
                    // Progress changes with time even when the saved export has
                    // not changed. Refresh independently of online requests so
                    // returning to the Home Screen does not leave an old snapshot.
                    if phase == .active || phase == .background {
                        WidgetCenter.shared.reloadAllTimelines()
                    }
                    if phase == .active { Task { await model.activate() } }
                    if phase == .background { AppDelegate.scheduleBackgroundRefresh() }
                }
        }
    }
}
