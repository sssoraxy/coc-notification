import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        TabView(selection: $model.selectedTab) {
            NavigationStack { DashboardView() }.tabItem { Label("升级", systemImage: "hammer.fill") }.tag(0)
            NavigationStack { WarsView() }.tabItem { Label("部落对战", systemImage: "shield.lefthalf.filled") }.tag(1)
            NavigationStack { SettingsView() }.tabItem { Label("设置", systemImage: "gearshape.fill") }.tag(2)
        }
        .sheet(isPresented: $model.showImport) { ImportView() }
        .sheet(item: $model.detail) {
            UpgradeDetailView(selection: $0).presentationDetents([.height(420), .large]).presentationDragIndicator(.visible)
        }
        .overlay(alignment: .top) {
            ToastBanner()
        }
        .alert("COC小助手", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("好", role: .cancel) { model.message = nil }
        } message: { Text(model.message ?? "") }
    }
}

struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var managing: Account?
    @State private var managingNotifications: Account?
    @State private var simulations: [String: BoostSimulation] = [:]
    var body: some View {
        TimelineView(DashboardTimelineSchedule(accounts: model.visibleAccounts)) { context in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    header
                    if let patch = model.pendingHotUpdate {
                        HotUpdateBanner(
                            patch: patch,
                            isApplying: model.isApplyingHotUpdate,
                            apply: { Task { await model.applyHotUpdate() } },
                            dismiss: { model.dismissHotUpdate() }
                        )
                    }
                    NotificationStatusCard(compact: true)
                    if let error = model.databaseError {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("村庄数据暂时无法读取", systemImage: "exclamationmark.triangle")
                                .font(.headline)
                            Text(error).font(.footnote).foregroundStyle(.secondary)
                            Button("重新读取") { Task { await model.activate() } }.buttonStyle(.bordered)
                        }.trackerCard()
                    } else if model.database.accounts.isEmpty { welcome }
                    if !model.database.accounts.isEmpty {
                        if model.database.accounts.count > 1 { accountSelector }
                        ForEach(model.visibleAccounts) { account in accountCard(account, date: context.date) }
                        Text("进度依据最近一次游戏导出计算。使用宝石、魔法物品或更换升级后，请重新导出同步。")
                            .font(.system(size: 10)).foregroundStyle(.secondary).padding(.horizontal, 4)
                    }
                }.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 16)
            }.background(AppPalette.background.ignoresSafeArea())
                .refreshable { await model.refreshOnline(force: true) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $managing) { AccountSettingsView(tag: $0.tag) }
        .sheet(item: $managingNotifications) {
            AccountNotificationSettingsView(tag: $0.tag)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: model.database.accounts) { _, accounts in
            simulations = simulations.filter { tag, simulation in
                accounts[tag].map { simulation.matches($0) } ?? false
            }
        }
        .onChange(of: model.selectedTab) { _, tab in if tab != 0 { simulations = [:] } }
    }
    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("COC小助手").font(.system(size: 25, weight: .bold, design: .rounded))
                let count = model.visibleAccounts.flatMap { $0.active(at: Date()) }.count
                let free = model.visibleAccounts.reduce(0) { $0 + $1.workSlots(for: .builder, at: Date()).free }
                Text("\(model.database.accounts.count) 个村庄 · \(count) 项升级 · 工人空闲 \(free)")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                ForEach(AppAppearance.allCases) { appearance in
                    Button { Task { await model.mutate { $0.settings.appearance = appearance } } } label: {
                        if model.appearance == appearance { Label(appearance.title, systemImage: "checkmark") }
                        else { Text(appearance.title) }
                    }
                }
            } label: {
                Image(systemName: "circle.lefthalf.filled").font(.system(size: 17)).frame(width: 32, height: 32)
            }.accessibilityLabel("外观设置")
            Button { model.showImport = true } label: {
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold)).frame(width: 34, height: 34)
                    .background(AppPalette.accent.opacity(0.10), in: Circle())
            }.accessibilityLabel("导入村庄数据").accessibilityIdentifier("importVillageButton")
        }
    }
    private var welcome: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(AppPalette.accent.opacity(0.07)).frame(width: 88, height: 88)
                Image(systemName: "building.2.crop.circle.fill").font(.system(size: 58)).foregroundStyle(AppPalette.accent)
            }.padding(.top, 8)
            VStack(spacing: 10) {
                Text("让村庄的进度，来到桌面").font(.title3.bold())
                Text("复制游戏中的数据导出，即可追踪建筑、研究与战宠升级。完成时，系统会提醒你。")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(5)
            }
            Button { Task { await model.importClipboard() } } label: {
                Label("读取剪贴板并导入", systemImage: "doc.on.clipboard").frame(maxWidth: .infinity).padding(.vertical, 7)
            }.buttonStyle(.borderedProminent).disabled(model.isImporting)
            NavigationLink { GuideView() } label: { Label("导入、桌面卡片与自动化教程", systemImage: "questionmark.circle").font(.footnote) }
        }.padding(8).trackerCard()
    }
    private var accountSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                accountChip("全部", tag: nil)
                ForEach(model.database.orderedAccounts) { account in accountChip(account.name, tag: account.tag) }
            }
        }
    }
    private func accountChip(_ name: String, tag: String?) -> some View {
        Button { Task { await model.selectAccount(tag) } } label: {
            Text(name).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 12).padding(.vertical, 6)
                .foregroundStyle(model.selectedAccount == tag ? Color.white : Color.secondary)
                .background(model.selectedAccount == tag ? AppPalette.accent : AppPalette.surface, in: Capsule())
        }.buttonStyle(.plain)
    }
    private func accountCard(_ account: Account, date: Date) -> some View {
        let simulation = simulations[account.tag]
        let preview = simulation?.preview ?? account
        let predicted = Dictionary(uniqueKeysWithValues: preview.upgrades.map { ($0.id, $0.end) })
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ThemeEmblem(theme: model.theme, size: 25, adaptive: true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(account.name)
                        .font(.system(size: 16, weight: .bold, design: model.theme.fontDesign))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(account.tag) · \(account.lastExport.formatted(.relative(presentation: .numeric)))同步")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button { managingNotifications = account } label: {
                    HStack(spacing: 3) {
                        Image(systemName: account.notifications.hasMutedOption ? "bell.slash" : "bell")
                        Text("管理通知")
                    }.font(.system(size: 11, weight: .semibold))
                }.buttonStyle(.bordered).controlSize(.small).fixedSize()
                    .accessibilityIdentifier("manageNotifications-\(account.tag)")
                Button { Task { await model.importClipboard(for: account.tag) } } label: {
                    HStack(spacing: 4) {
                        if model.syncingTag == account.tag { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.triangle.2.circlepath") }
                        Text("同步")
                    }.font(.system(size: 11, weight: .semibold))
                }.buttonStyle(.bordered).controlSize(.small).fixedSize().disabled(model.isImporting)
                    .accessibilityIdentifier("syncVillage-\(account.tag)")
                Menu {
                    Button("管理账号", systemImage: "person.crop.circle") { managing = account }
                    Button("打开游戏", systemImage: "arrow.up.right.square") { model.openGame() }
                } label: { Image(systemName: "ellipsis").frame(width: 22, height: 28).foregroundStyle(.secondary) }
                    .accessibilityIdentifier("villageActions-\(account.tag)")
            }
            let items = account.active(at: date)
            if !account.cooldowns.isEmpty {
                CooldownCard(account: account, date: date, theme: model.theme)
            }
            if items.isEmpty {
                Label("当前没有进行中的升级", systemImage: "checkmark.circle").font(.subheadline)
                    .foregroundStyle(model.theme.readyColor(in: colorScheme)).padding(.vertical, 10)
            } else {
                ForEach(UpgradeCategory.allCases) { category in
                    let upgrades = items.filter { $0.category == category }
                    if !upgrades.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .center, spacing: 5) {
                                Label(category.title, systemImage: category.symbol)
                                    .accessibilityIdentifier("upgradeCategory-\(category.rawValue)-\(account.tag)")
                                if let potion = SimulationPotion.forCategory(category) {
                                    PotionSimulationControl(potion: potion, accountTag: account.tag,
                                                            count: simulation?.count(of: potion) ?? 0,
                                                            color: AppPalette.color(for: category, theme: model.theme),
                                                            add: { addPotion(potion, for: account) },
                                                            remove: { removePotion(potion, for: account.tag) })
                                }
                                Spacer(minLength: 0)
                                if category == .builder || category == .lab {
                                    let slots = account.workSlots(for: category, at: date)
                                    Text("空闲 \(slots.availability)").fixedSize()
                                } else { Text("\(upgrades.count) 项").fixedSize() }
                            }.font(.system(size: 10, weight: .semibold, design: model.theme.fontDesign)).foregroundStyle(AppPalette.color(for: category, theme: model.theme))
                            let boosts = account.activeBoosts(for: category, at: date)
                            if !boosts.isEmpty {
                                BoostFlowLayout(spacing: 8) {
                                    ForEach(boosts) { boost in
                                        HStack(spacing: 3) {
                                            Text(boost.title)
                                            CountdownText(end: boost.end, finishedText: "已结束", date: date, showsDays: false, live: true)
                                        }.font(.system(size: 9, weight: .medium))
                                            .accessibilityElement(children: .combine)
                                            .accessibilityIdentifier("boostHeader-\(category.rawValue)-\(boost.id)")
                                    }
                                }.foregroundStyle(AppPalette.color(for: category, theme: model.theme))
                            }
                            ForEach(upgrades) { item in
                                let simulated = SimulationPotion.forCategory(category).map { simulation?.count(of: $0) ?? 0 } ?? 0
                                let end = simulated > 0 ? predicted[item.id] : nil
                                Button { model.detail = UpgradeSelection(tag: account.tag, upgradeID: item.id, simulatedEnd: end) } label: {
                                    DashboardUpgradeRow(item: item, date: date, style: model.database.settings.progress,
                                                        theme: model.theme, simulatedEnd: end)
                                }.buttonStyle(.plain).accessibilityIdentifier("upgrade-\(item.id)")
                            }
                        }
                    }
                }
            }
            if date.timeIntervalSince(account.lastExport) > 86400 {
                Label("已超过一天未同步，建议重新导出", systemImage: "clock.badge.exclamationmark")
                    .font(.caption2).foregroundStyle(.orange.opacity(0.85))
            }
            let completed = account.upgrades.filter { $0.end <= date }
            if !completed.isEmpty {
                DisclosureGroup("已完成 \(completed.count) 项") {
                    ForEach(completed) { item in
                        Button { model.detail = UpgradeSelection(tag: account.tag, upgradeID: item.id) } label: {
                            UpgradeRow(item: item, date: date, theme: model.theme, style: .bars, compact: true, tint: AppPalette.color(for: item.category, theme: model.theme)).padding(.vertical, 3)
                        }.buttonStyle(.plain)
                    }
                }.font(.caption).foregroundStyle(.secondary)
            }
        }.trackerCard(theme: model.theme)
    }
    private func addPotion(_ potion: SimulationPotion, for account: Account) {
        var simulation = simulations[account.tag] ?? BoostSimulation(original: account)
        simulation.addPotion(potion)
        simulations[account.tag] = simulation
    }
    private func removePotion(_ potion: SimulationPotion, for tag: String) {
        guard var simulation = simulations[tag] else { return }
        simulation.removePotion(potion)
        if simulation.isActive { simulations[tag] = simulation }
        else { simulations.removeValue(forKey: tag) }
    }
}

private struct DashboardTimelineSchedule: TimelineSchedule {
    let accounts: [Account]
    func entries(from startDate: Date, mode: Mode) -> DashboardRefreshDates {
        DashboardRefreshDates(accounts: accounts, from: startDate)
    }
}

// Wrap whole name/countdown pairs so simultaneous boosts stay readable on
// narrow phones and larger text sizes, without truncating a second boost.
struct BoostFlowLayout: Layout {
    var spacing: CGFloat = 5
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangement(width: proposal.width ?? 320, subviews: subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrangement(width: bounds.width, subviews: subviews)
        for (index, point) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                                  anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
    private func arrangement(width: CGFloat, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let width = max(0, width)
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        var positions: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            positions.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: width, height: y + rowHeight), positions)
    }
}

struct NotificationStatusCard: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL
    var compact = false
    var body: some View {
        let report = model.notifications
        let quietHoursActive = model.database.settings.notificationQuietHours.contains(Date())
        if compact {
            Text(model.database.settings.notificationsEnabled ? (report.allowed ? "\(report.scheduled) 条通知已安排" : "系统通知未开启") : "通知已暂停")
                .font(.system(size: 11, weight: .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("scheduledNotificationCount")
                .padding(.horizontal, 10).padding(.vertical, 9)
                .background(Color.green.opacity(0.065), in: RoundedRectangle(cornerRadius: 10))
        } else {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: report.allowed ? (quietHoursActive ? "moon.zzz.fill" : "bell.badge.fill") : "bell.slash.fill")
                    .font(.title3).foregroundStyle(report.allowed ? Color(hex: 0x8ADDB2) : .orange)
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.database.settings.notificationsEnabled ? (report.allowed && quietHoursActive ? "免打扰中" : report.title) : "升级提醒已暂停").font(.system(size: 14, weight: .semibold))
                    if report.allowed, model.database.settings.notificationsEnabled {
                        Text("已安排 \(report.scheduled) 条提醒" + (report.nextDate.map { " · 下一条 " + $0.formatted(.dateTime.month().day().hour().minute()) } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            if !report.allowed {
                Button(report.authorization == .denied ? "前往系统设置开启通知" : "允许升级完成通知") {
                    if report.authorization == .denied { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) }
                    else { Task { await model.requestNotifications() } }
                }.buttonStyle(.bordered).font(.caption.bold())
            } else if !report.alertEnabled || !report.soundEnabled {
                Button("在系统设置检查横幅与声音") { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) }.font(.caption)
            }
            if let error = report.error { Text(error).font(.caption).foregroundStyle(.orange) }
            if report.total > NotificationPlan.limit {
                LabeledContent("未来提醒", value: "\(report.total) 条")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.padding(16).background(Color(hex: 0x8ADDB2).opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

struct HotUpdateBanner: View {
    let patch: GameDataPatch
    let isApplying: Bool
    let apply: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(AppPalette.accent.opacity(0.14))
                    .frame(width: 30, height: 30)
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppPalette.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("发现游戏资料热更新")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                if !patch.summary.isEmpty {
                    Text(patch.summary)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            Button(action: apply) {
                if isApplying {
                    ProgressView().controlSize(.mini)
                } else {
                    Text("更新").font(.system(size: 11, weight: .semibold))
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .fixedSize()
            .disabled(isApplying)
            .accessibilityIdentifier("applyHotUpdateButton")
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .disabled(isApplying)
            .accessibilityLabel("稍后更新")
            .accessibilityIdentifier("dismissHotUpdateButton")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(AppPalette.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(AppPalette.accent.opacity(0.22), lineWidth: 0.75)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hotUpdateBanner")
    }
}

struct UpgradeDetailView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let selection: UpgradeSelection
    var body: some View {
        NavigationStack {
            if let account = model.database.accounts[selection.tag], let item = account.upgrades.first(where: { $0.id == selection.upgradeID }) {
                let end = selection.simulatedEnd ?? item.end
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    List {
                        Section {
                            VStack(spacing: 16) {
                                UpgradeIcon(item: item, color: AppPalette.color(for: item.category), size: 90)
                                Text(item.label).font(.title2.bold()).multilineTextAlignment(.center)
                                Text(DisplayTime.remaining(until: end, now: context.date)).font(.title3.monospacedDigit()).foregroundStyle(AppPalette.accent)
                                ProgressMark(item: item, date: context.date, color: AppPalette.accent, style: .bars)
                            }.frame(maxWidth: .infinity).padding(.vertical, 18)
                        }
                        if let simulatedEnd = selection.simulatedEnd {
                            Section("药水模拟") {
                                LabeledContent("模拟完成", value: CompletionTime.text(simulatedEnd))
                                Text("模拟仅用于试算，实际通知仍按原完成时间安排。")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Section("完成提醒") {
                            LabeledContent("预计完成", value: item.end.formatted(.dateTime.year().month().day().hour().minute().second()))
                            LabeledContent("所属账号", value: account.name)
                            LabeledContent("通知", value: notificationStatus(item))
                            Text("完成时间以最近导出与已记录的加成为依据。专注模式或通知摘要可能使横幅延后显示。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Section("升级信息") {
                            LabeledContent("类别", value: item.category.title)
                            LabeledContent("数据同步", value: account.lastExport.formatted(date: .abbreviated, time: .standard))
                            if item.goblin {
                                Label(item.category == .lab ? "由哥布林研究工人负责" : "由哥布林建筑工人负责", systemImage: "person.fill")
                            }
                            if item.helperAssigned { Label("已分配助手", systemImage: "person.fill.badge.plus") }
                            if let end = item.helperEnd { LabeledContent("本次助手工作结束", value: end.formatted(date: .omitted, time: .standard)) }
                            if item.geared { Text("该建筑已改装，当前升级仍按家乡建筑计算。") }
                            Text(item.durationEstimated ? "完整升级时长未知，进度条从首次导入估算；完成提醒使用导出的剩余时间计算。" : "进度条使用游戏资料中的升级时长估算，完成提醒使用导出的剩余时间计算。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Button("打开部落冲突") { model.openGame() }
                    }
                }.navigationTitle("升级详情").navigationBarTitleDisplayMode(.inline)
            } else {
                VStack(spacing: 12) {
                    Text("升级记录已更新").font(.headline)
                    Button("查看最新进度") { dismiss() }
                }.frame(maxWidth: .infinity).padding(24)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button("关闭详情") { dismiss() }.font(.subheadline.weight(.medium)).padding(.vertical, 8)
        }
    }
    private func notificationStatus(_ item: Upgrade) -> String {
        if item.end <= Date() { return "已到完成时间" }
        if !model.notifications.allowed { return "尚未授权" }
        if !model.database.settings.notificationsEnabled { return "已暂停" }
        if let account = model.database.accounts[selection.tag], !account.notifications.allows(upgrade: item) {
            return "已在管理通知中关闭建筑大师基地提醒"
        }
        if model.database.settings.notificationQuietHours.contains(item.end) { return "完成时间在免打扰时段，不发送通知" }
        let scheduled = NotificationPlan.next(database: model.database, now: Date()).contains { $0.accountTag == selection.tag && abs($0.date.timeIntervalSince(item.end)) < 1 }
        return scheduled && model.notifications.error == nil ? "已安排系统提醒" : "等待排程，请检查通知状态"
    }
}

struct CooldownCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let account: Account
    let date: Date
    var theme = AppTheme.elixir
    var body: some View {
        HStack(spacing: 6) {
            ForEach(account.cooldowns) { cooldown in
                VStack(spacing: 3) {
                    Label(cooldown.kind.title, systemImage: cooldown.kind.symbol)
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                    if cooldown.effectiveReadyAt <= date {
                        Text("已就绪").font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.readyColor(in: colorScheme)).frame(height: 16)
                    } else {
                        CountdownText(end: cooldown.effectiveReadyAt, finishedText: "已就绪", date: date, showsDays: false, live: true)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(AppPalette.color(for: .other, theme: theme)).frame(height: 16)
                    }
                }.frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background {
                        ThemeSurface(theme: theme, appCard: true, appBackground: AppPalette.background)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(cooldown.kind.title)，\(DisplayTime.remaining(until: cooldown.effectiveReadyAt, now: date, finishedText: "已就绪", showsDays: false))")
                    .accessibilityIdentifier("cooldown-\(cooldown.kind.rawValue)")
            }
        }
    }
}

struct DashboardUpgradeRow: View {
    let item: Upgrade
    let date: Date
    let style: ProgressStyle
    var theme = AppTheme.elixir
    var simulatedEnd: Date? = nil
    private var completion: Date { simulatedEnd ?? item.end }
    private var color: Color { AppPalette.color(for: item.category, theme: theme) }
    var body: some View {
        HStack(spacing: 8) {
            UpgradeIcon(item: item, color: color, size: 28)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .top, spacing: 4) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(item.name).font(.system(size: 13, weight: .semibold, design: theme.fontDesign))
                                .lineLimit(1).minimumScaleFactor(0.8)
                            Text(item.supercharge ? "充能" : "→ \(item.targetLevel)").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        CountdownText(end: completion, date: date, live: true).font(.system(size: 11, weight: .medium)).foregroundStyle(color)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(item.progressText(at: date))
                            .font(.system(size: 9, weight: .semibold)).monospacedDigit().foregroundStyle(color)
                            .padding(.horizontal, 5).padding(.vertical, 1).background(color.opacity(0.10), in: Capsule())
                        Text(CompletionTime.text(completion)).font(.system(size: 10)).monospacedDigit()
                            .foregroundStyle(simulatedEnd == nil ? Color.secondary : color)
                            .accessibilityIdentifier("completionTime-\(item.id)")
                    }.fixedSize(horizontal: true, vertical: false)
                }
                if style == .bars {
                    ThemeProgressBar(theme: theme, progress: item.progress(at: date), color: color).frame(height: 3)
                } else {
                    ProgressMark(item: item, date: date, color: color, style: style == .rings ? .bars : style, compact: true).frame(height: 3)
                }
            }
        }.padding(.vertical, 3).foregroundStyle(.primary)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(item.label)，\(DisplayTime.remaining(until: completion, now: date))，\(simulatedEnd == nil ? "完成时间" : "模拟完成时间") \(CompletionTime.text(completion))")
    }
}
