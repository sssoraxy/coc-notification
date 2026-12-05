import SwiftUI
import WidgetKit

struct WidgetSharingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var lastRead: SharedStore.WidgetRead?
    @State private var sharedCount: Int?
    @State private var queryRead: SharedStore.WidgetRead?
    @State private var installedCards: [String] = []
    @State private var entitlementsFile: URL?
    @State private var problem: String?
    var body: some View {
        List {
            Section("共享状态") {
                Label(SharedStore.hasSharedContainer ? "应用可访问共享容器" : "当前签名未授权共享容器",
                      systemImage: SharedStore.hasSharedContainer ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(SharedStore.hasSharedContainer ? Color.green : Color.orange)
                LabeledContent("应用内账号", value: "\(model.database.accounts.count)")
                LabeledContent("共享账号", value: sharedCount.map(String.init) ?? "无法读取")
                LabeledContent("桌面当前账号", value: model.database.settings.widgetAccountTag.flatMap { model.database.accounts[$0]?.name } ?? "全部村庄")
                if let lastRead {
                    LabeledContent("小组件最近读取", value: lastRead.date.formatted(date: .abbreviated, time: .standard))
                    LabeledContent("小组件读取账号", value: "\(lastRead.accounts)")
                    if let kind = lastRead.kind { LabeledContent("最近读取卡片", value: kind == "current" ? "当前账号" : "自选账号") }
                } else {
                    Text("尚未收到小组件的读取记录。添加卡片后返回本页重新检查。") .font(.caption).foregroundStyle(.secondary)
                }
                if let queryRead {
                    LabeledContent("账号列表最近查询", value: queryRead.date.formatted(date: .abbreviated, time: .standard))
                    LabeledContent("查询账号数", value: "\(queryRead.accounts)")
                }
                LabeledContent("已添加卡片", value: installedCards.isEmpty ? "未读取到" : installedCards.joined(separator: "、"))
                if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
                Button("同步账号并刷新小组件") {
                    do {
                        try SharedStore.migrateLocalAccountsIfNeeded()
                        model.load()
                        WidgetCenter.shared.reloadAllTimelines()
                        check()
                        model.showToast(SharedStore.hasSharedContainer ? "已请求刷新，稍后可重新检查小组件读取记录。" : "共享权限缺失，请检查 LCSign 的 App Group 配置。")
                    } catch { problem = error.localizedDescription }
                }
                Button("重新检查") { check() }
                ShareLink(item: diagnosticText) { Label("分享小组件诊断", systemImage: "square.and.arrow.up") }
            }
            Section("LCSign 重签检查") {
                Text("新版 IPA 为主程序和桌面扩展都保留了 App Group 声明。重签时需要同时签名二者，保留应用组权限，并确保描述文件允许该组。")
                Text("如果只添加签名后仍显示「未授权」，说明当前安装包没有获得共享组访问权限。需要使用支持相同 App Group 的签名配置重新签名；在应用里添加账号无法补上这项系统权限。")
                Text("先添加「当前账号」卡片，应用首页切换村庄后会请求更新桌面。如果当前账号卡片可显示，但自选账号卡片不可选择，则重点检查账号查询；若两者都停在占位内容，则需检查扩展签名与加载。")
                Text("在 LCSign 项目配置的「Entitlements → 导入」可导入下方权限文件。该选项只在证书签名时生效，描述文件也必须允许该共享组。「移除 Embedded」保持关闭，主程序和桌面扩展都需要签名。")
                if let entitlementsFile {
                    ShareLink(item: entitlementsFile) { Label("导出 LCSign 应用组权限文件", systemImage: "doc.badge.arrow.up") }
                }
            }
            Section("诊断信息") {
                LabeledContent("当前包名", value: Bundle.main.bundleIdentifier ?? "未知")
                LabeledContent("应用组", value: SharedStore.groupID)
                LabeledContent("描述文件应用组", value: SharedStore.profileGroupIDs.isEmpty ? "未发现声明" : SharedStore.profileGroupIDs.joined(separator: "\n"))
                LabeledContent("桌面扩展包名", value: SharedStore.widgetBundleIdentifier ?? "未找到扩展")
                LabeledContent("扩展描述文件应用组", value: SharedStore.widgetProfileGroupIDs.isEmpty ? "未发现声明" : SharedStore.widgetProfileGroupIDs.joined(separator: "\n"))
            }.font(.caption).textSelection(.enabled)
        }.navigationTitle("小组件共享检查").navigationBarTitleDisplayMode(.inline).onAppear { check() }
    }
    private func check() {
        do { sharedCount = try SharedStore.loadShared().accounts.count; problem = nil }
        catch { sharedCount = nil; problem = error.localizedDescription }
        lastRead = SharedStore.lastWidgetRead()
        queryRead = SharedStore.lastWidgetQuery()
        entitlementsFile = try? SharedStore.signingEntitlementsFile()
        WidgetCenter.shared.getCurrentConfigurations { result in
            Task { @MainActor in
                if let cards = try? result.get() {
                    installedCards = cards.map { $0.kind == "VillageTrackerCurrentV2" ? "当前账号" : $0.kind == "VillageTrackerConfiguredV2" ? "自选账号" : $0.kind }
                }
            }
        }
    }
    private var diagnosticText: String {
        """
        COC小助手 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2.0") 小组件诊断
        主应用：\(Bundle.main.bundleIdentifier ?? "未知")
        桌面扩展：\(SharedStore.widgetBundleIdentifier ?? "未找到")
        共享组：\(SharedStore.groupID)
        主应用可访问共享容器：\(SharedStore.hasSharedContainer)
        应用内账号：\(model.database.accounts.count)，共享账号：\(sharedCount.map(String.init) ?? "无法读取")
        主应用描述文件应用组：\(SharedStore.profileGroupIDs.joined(separator: ", "))
        扩展描述文件应用组：\(SharedStore.widgetProfileGroupIDs.joined(separator: ", "))
        小组件最近读取：\(lastRead.map { $0.date.formatted(date: .numeric, time: .standard) + " / " + ($0.kind ?? "未知") + " / \($0.accounts) 个账号" } ?? "无记录")
        账号列表最近查询：\(queryRead.map { $0.date.formatted(date: .numeric, time: .standard) + " / \($0.accounts) 个账号" } ?? "无记录")
        已添加卡片：\(installedCards.joined(separator: ", "))
        \(problem ?? "")
        """
    }
}
