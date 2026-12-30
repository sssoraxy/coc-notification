import SwiftUI
import WidgetKit

struct WidgetSharingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var currentRead: SharedStore.WidgetRead?
    @State private var configurableRead: SharedStore.WidgetRead?
    @State private var sharedCount: Int?
    @State private var queryRead: SharedStore.WidgetRead?
    @State private var installedCards: [String] = []
    @State private var problem: String?
    var body: some View {
        List {
            Section("共享状态") {
                Label(SharedStore.hasSharedContainer ? "应用可访问共享容器" : "共享容器暂时不可用",
                      systemImage: SharedStore.hasSharedContainer ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(SharedStore.hasSharedContainer ? Color.green : Color.orange)
                LabeledContent("应用内账号", value: "\(model.database.accounts.count)")
                LabeledContent("共享账号", value: sharedCount.map(String.init) ?? "无法读取")
                LabeledContent("桌面当前账号", value: model.database.settings.widgetAccountTag.flatMap { model.database.accounts[$0]?.name } ?? "全部村庄")
                widgetReadStatus(title: "当前账号", read: currentRead)
                widgetReadStatus(title: "自选账号", read: configurableRead)
                if let queryRead {
                    LabeledContent("账号列表最近查询", value: queryRead.date.formatted(date: .abbreviated, time: .standard))
                    LabeledContent("查询账号数", value: "\(queryRead.accounts)")
                    if let error = queryRead.error { Text(error).font(.caption).foregroundStyle(.orange) }
                }
                LabeledContent("已添加卡片", value: installedCards.isEmpty ? "未读取到" : installedCards.joined(separator: "、"))
                if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
                Button("同步账号并刷新小组件") {
                    guard let snapshot = model.load() else { problem = model.databaseError; return }
                    model.refreshWidgets(after: snapshot)
                    check()
                    guard snapshot.widgetSynced else {
                        model.showToast("共享暂时不可用，村庄数据已保留在本机。")
                        return
                    }
                    model.showToast("已请求刷新，稍后可重新检查小组件读取记录。")
                    Task { await model.synchronizeNotifications() }
                }
                Button("重新检查") { check() }
                ShareLink(item: diagnosticText) { Label("分享小组件诊断", systemImage: "square.and.arrow.up") }
            }
            Section("诊断信息") {
                LabeledContent("当前包名", value: Bundle.main.bundleIdentifier ?? "未知")
                LabeledContent("应用组", value: SharedStore.groupID)
                LabeledContent("主应用描述文件应用组", value: SharedStore.appProfileGroupIDs.isEmpty ? "未发现声明" : SharedStore.appProfileGroupIDs.joined(separator: "\n"))
                LabeledContent("桌面扩展包名", value: SharedStore.widgetBundleIdentifier ?? "未找到扩展")
                LabeledContent("扩展描述文件应用组", value: SharedStore.widgetProfileGroupIDs.isEmpty ? "未发现声明" : SharedStore.widgetProfileGroupIDs.joined(separator: "\n"))
                LabeledContent("双方共同授权应用组", value: SharedStore.mutuallyAuthorizedProfileGroupIDs.isEmpty ? "没有共同授权" : SharedStore.mutuallyAuthorizedProfileGroupIDs.joined(separator: "\n"))
            }.font(.caption).textSelection(.enabled)
        }.navigationTitle("小组件共享检查").navigationBarTitleDisplayMode(.inline).onAppear { check() }
    }
    private func check() {
        do { sharedCount = try SharedStore.loadShared().accounts.count; problem = nil }
        catch { sharedCount = nil; problem = error.localizedDescription }
        currentRead = SharedStore.lastWidgetRead(kind: "current")
        configurableRead = SharedStore.lastWidgetRead(kind: "configurable")
        queryRead = SharedStore.lastWidgetQuery()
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
        COC小助手 \(UpdateService.shared.current.text)（构建 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "未知")）小组件诊断
        主应用：\(Bundle.main.bundleIdentifier ?? "未知")
        桌面扩展：\(SharedStore.widgetBundleIdentifier ?? "未找到")
        共享组：\(SharedStore.groupID)
        主应用可访问共享容器：\(SharedStore.hasSharedContainer)
        应用内账号：\(model.database.accounts.count)，共享账号：\(sharedCount.map(String.init) ?? "无法读取")
        主应用描述文件应用组：\(SharedStore.profileGroupIDs.joined(separator: ", "))
        扩展描述文件应用组：\(SharedStore.widgetProfileGroupIDs.joined(separator: ", "))
        双方共同授权应用组：\(SharedStore.mutuallyAuthorizedProfileGroupIDs.joined(separator: ", "))
        当前账号小组件：\(readSummary(currentRead))
        自选账号小组件：\(readSummary(configurableRead))
        账号列表最近查询：\(queryReadSummary)
        已添加卡片：\(installedCards.joined(separator: ", "))
        \(problem ?? "")
        """
    }
    @ViewBuilder
    private func widgetReadStatus(title: String, read: SharedStore.WidgetRead?) -> some View {
        if let read {
            LabeledContent("\(title)卡片最近阶段", value: stageDescription(read.stage))
            LabeledContent("\(title)卡片最近读取", value: read.date.formatted(date: .abbreviated, time: .standard))
            LabeledContent("\(title)卡片读取账号", value: "\(read.accounts)")
            if let error = read.error { Text(error).font(.caption).foregroundStyle(.orange) }
        } else {
            LabeledContent("\(title)卡片最近阶段", value: "暂无记录")
        }
    }
    private func readSummary(_ read: SharedStore.WidgetRead?) -> String {
        guard let read else { return "无记录" }
        let date = read.date.formatted(date: .numeric, time: .standard)
        let error = read.error.map { " / 错误：\($0)" } ?? ""
        let build = read.build.map { " / 构建 \($0)" } ?? ""
        return "\(date)\(build) / \(stageDescription(read.stage)) / \(read.accounts) 个账号\(error)"
    }
    private var queryReadSummary: String {
        guard let queryRead else { return "无记录" }
        let date = queryRead.date.formatted(date: .numeric, time: .standard)
        let error = queryRead.error.map { " / 错误：\($0)" } ?? ""
        return "\(date) / \(queryRead.accounts) 个账号\(error)"
    }
    private func stageDescription(_ stage: String?) -> String {
        switch stage {
        case "placeholder": return "占位视图，尚未返回时间线"
        case "placeholder-data": return "占位阶段已读取共享数据"
        case "placeholder-missing": return "占位阶段尚未取得账号或共享数据"
        case "placeholder-backup": return "占位阶段已读取备份"
        case "placeholder-error": return "占位阶段读取共享数据失败"
        case "timeline": return "时间线已载入"
        case "timeline-backup": return "时间线暂用备份，稍后重试"
        case "timeline-missing": return "时间线尚未取得共享数据，稍后重试"
        case "snapshot": return "快照已载入"
        case "snapshot-backup": return "快照暂用备份"
        case "snapshot-missing": return "快照尚未取得共享数据"
        case "timeline-error": return "时间线读取失败"
        case "snapshot-error": return "快照读取失败"
        case "timeline-starting": return "开始生成时间线"
        case "snapshot-starting": return "开始生成快照"
        case "account-query": return "账号列表查询"
        case "account-query-error": return "账号列表查询失败"
        default: return stage ?? "无阶段记录"
        }
    }
}
