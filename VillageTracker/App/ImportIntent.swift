import AppIntents
import WidgetKit

struct ImportVillageIntent: AppIntent {
    static var title: LocalizedStringResource = "导入部落冲突数据"
    static var description = IntentDescription("导入从游戏复制的村庄 JSON，更新桌面小组件并安排升级完成通知。")
    static var openAppWhenRun = false
    @Parameter(title: "村庄数据", description: "传入「获取剪贴板」的结果，或游戏导出的完整 JSON。") var exportText: String
    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let parsed = try ExportParser.parse(exportText)
        let changed = try SharedStore.update { database in
            let changed = ExportParser.merge(parsed, into: &database)
            WidgetAccountSelection.select(parsed.tag, in: &database)
            return changed
        }
        let report = await NotificationService.shared.synchronize()
        WidgetCenter.shared.reloadAllTimelines()
        if !changed { return .result(dialog: "这份数据已导入，当前数据未改变。") }
        if let error = report.error { throw TrackerError.message("数据已保存，但通知排程失败：\(error)") }
        if !report.allowed { return .result(dialog: "村庄已导入。请打开COC小助手并允许通知，才能收到升级完成提醒。") }
        let database = try SharedStore.load()
        if database.settings.confirmImport, database.settings.notificationsEnabled {
            await NotificationService.shared.confirmImport(name: database.accounts[parsed.tag]?.name ?? parsed.name,
                count: database.accounts[parsed.tag]?.active(at: Date()).count ?? 0)
        }
        let message = "村庄已更新，已安排 \(report.scheduled) 条系统提醒。"
        return .result(dialog: IntentDialog(stringLiteral: message))
    }
}

struct VillageShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ImportVillageIntent(), phrases: ["用\(.applicationName)导入村庄"], shortTitle: "导入村庄", systemImageName: "square.and.arrow.down")
    }
}
