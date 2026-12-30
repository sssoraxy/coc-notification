import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @State private var apiKey = ""
    @State private var testing = false
    var body: some View {
        Form {
            Section("应用外观") {
                Toggle("跟随系统外观", isOn: Binding(get: { model.appearance == .system }, set: { follows in
                    Task { await model.mutate { $0.settings.appearance = follows ? .system : (colorScheme == .dark ? .dark : .light) } }
                })).accessibilityIdentifier("followSystemAppearance")
                if model.appearance != .system {
                    Picker("外观", selection: Binding(get: { model.appearance }, set: { appearance in
                        Task { await model.mutate { $0.settings.appearance = appearance } }
                    })) {
                        Text("浅色").tag(AppAppearance.light)
                        Text("深色").tag(AppAppearance.dark)
                    }.pickerStyle(.segmented).accessibilityIdentifier("manualAppearance")
                }
            }
            Section {
                NotificationStatusCard().listRowInsets(EdgeInsets())
                Toggle("升级完成提醒", isOn: setting(\.notificationsEnabled))
                Button {
                    testing = true
                    Task {
                        defer { testing = false }
                        do {
                            try await NotificationService.shared.test()
                            model.showToast("已安排测试通知，5 秒后检查；可立即锁屏。")
                            model.notifications = await NotificationService.shared.synchronize()
                        } catch { model.message = error.localizedDescription }
                    }
                } label: { Text(testing ? "正在安排…" : "5 秒后发送测试通知") }.disabled(testing)
                    .accessibilityIdentifier("sendTestNotification")
                Button("打开系统通知设置") { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) }
                Toggle("快捷指令导入成功提醒", isOn: setting(\.confirmImport))
            } header: { Text("系统通知") }
            Section {
                Toggle("启用免打扰", isOn: quietHoursBinding(\.isEnabled))
                    .accessibilityIdentifier("quietHoursEnabled")
                if model.database.settings.notificationQuietHours.isEnabled {
                    DatePicker("开始时间", selection: quietTimeBinding(start: true), displayedComponents: .hourAndMinute)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                        .accessibilityIdentifier("quietHoursStart")
                    DatePicker("结束时间", selection: quietTimeBinding(start: false), displayedComponents: .hourAndMinute)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                        .accessibilityIdentifier("quietHoursEnd")
                    Label("每天 " + model.database.settings.notificationQuietHours.timeRangeText, systemImage: "moon.zzz.fill")
                        .font(.subheadline).foregroundStyle(AppPalette.accent)
                        .accessibilityIdentifier("quietHoursSummary")
                }
            } header: { Text("免打扰时间段") }
            Section("桌面小组件") {
                Picker("当前桌面账号", selection: Binding(get: { model.database.settings.widgetAccountTag }, set: { tag in
                    Task { await model.selectAccount(tag) }
                })) {
                    Text("全部村庄").tag(String?.none)
                    ForEach(model.database.orderedAccounts) { account in Text(account.name).tag(Optional(account.tag)) }
                }
                NavigationLink { ThemeSelectionView() } label: {
                    LabeledContent("主题与卡片风格", value: model.theme.title)
                }.accessibilityIdentifier("themeSelection")
                Picker("进度样式", selection: setting(\.progress)) {
                    ForEach(ProgressStyle.allCases) { Text($0.title).tag($0) }
                }
                NavigationLink("小组件共享检查") { WidgetSharingView() }
                if !SharedStore.hasSharedContainer {
                    Label("小组件共享暂时不可用", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            Section {
                Picker("部落对战结束前提醒", selection: setting(\.warAlertMinutes)) {
                    Text("关闭").tag(0)
                    ForEach([15, 30, 60, 120], id: \.self) { Text("提前 \($0) 分钟").tag($0) }
                }
                SecureField("备用 RoyaleAPI 代理密钥（可选）", text: $apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("保存备用密钥") {
                    do { try APIKeyStore.save(apiKey); model.message = "密钥已保存到系统钥匙串。" }
                    catch { model.message = error.localizedDescription }
                }
                Button("刷新游戏资料、部落对战与图标") { Task { await model.refreshOnline(force: true) } }.disabled(model.isRefreshing)
                if model.isRefreshing { HStack { ProgressView(); Text("正在更新资料…").font(.caption) } }
            } header: { Text("部落对战与游戏资料") }
            Section("账号") {
                ForEach(model.database.orderedAccounts) { account in
                    NavigationLink { AccountSettingsView(tag: account.tag, embedded: true) } label: {
                        LabeledContent(account.name, value: account.tag)
                    }
                }
                Button("导入其他村庄") { model.showImport = true }
            }
            Section("关于") {
                LabeledContent("COC小助手", value: UpdateService.shared.current.text)
                UpdateStatusView()
                Link("Supercell 粉丝内容政策", destination: URL(string: "https://supercell.com/en/fan-content-policy/")!)
                Link("ClashKing", destination: URL(string: "https://clashk.ing")!)
                Link("工人小屋图标素材 · RainbowLauncher / CC0", destination: URL(string: "https://blendswap.com/blend/13406")!)
            }
        }.navigationTitle("设置").onAppear { apiKey = APIKeyStore.read() }
    }
    private func setting<T>(_ keyPath: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { model.database.settings[keyPath: keyPath] }, set: { value in
            Task { await model.mutate { $0.settings[keyPath: keyPath] = value } }
        })
    }
    private func quietHoursBinding<Value>(_ keyPath: WritableKeyPath<QuietHours, Value>) -> Binding<Value> {
        Binding(get: { model.database.settings.notificationQuietHours[keyPath: keyPath] }, set: { value in
            Task { await model.mutate { database in
                var quietHours = database.settings.notificationQuietHours
                quietHours[keyPath: keyPath] = value
                database.settings.quietHours = quietHours
            } }
        })
    }
    private func quietTimeBinding(start: Bool) -> Binding<Date> {
        Binding(get: {
            let quietHours = model.database.settings.notificationQuietHours
            return quietHours.date(for: start ? quietHours.startMinute : quietHours.endMinute)
        }, set: { value in
            Task { await model.mutate { database in
                var quietHours = database.settings.notificationQuietHours
                if start { quietHours.startMinute = QuietHours.minute(from: value) }
                else { quietHours.endMinute = QuietHours.minute(from: value) }
                database.settings.quietHours = quietHours
            } }
        })
    }
}

struct AccountSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let tag: String
    var embedded = false
    @State private var name = ""
    @State private var nameFeedback: String?
    @FocusState private var editingName: Bool
    @State private var builders = 0
    @State private var extraBuilders = -1
    @State private var extraResearchers = -1
    @State private var confirmDelete = false
    var body: some View {
        Group {
            if embedded { form }
            else {
                NavigationStack {
                    form.toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
                }
            }
        }.onAppear {
            name = model.database.accounts[tag]?.name ?? tag
            builders = model.database.accounts[tag]?.customBuilders ?? 0
            extraBuilders = model.database.accounts[tag]?.extraBuilderSlots ?? -1
            extraResearchers = model.database.accounts[tag]?.extraResearchSlots ?? -1
        }
    }
    private func updateName(_ requested: String?) {
        editingName = false
        do {
            let saved = try model.saveAccountName(requested, for: tag)
            name = saved.name
            let action = requested == nil ? "已恢复自动名称" : "已保存村庄名称"
            nameFeedback = saved.widgetSynced ? action : action + "，共享恢复后将同步到小组件。"
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            nameFeedback = error.localizedDescription
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
    private var form: some View {
        Form {
            Section {
                TextField("名称", text: $name).focused($editingName)
                    .onChange(of: editingName) { _, focused in
                        if focused { nameFeedback = nil }
                    }
                LabeledContent("玩家标签", value: tag)
                Button("保存名称") { updateName(name) }
                Button("恢复自动名称") { updateName(nil) }
            } header: {
                Text("账号名称")
            } footer: {
                if let nameFeedback { Text(nameFeedback) }
            }
            Section {
                Picker("常驻建筑工人", selection: $builders) {
                    Text("自动识别（\(model.database.accounts[tag]?.detectedBuilders ?? 0)）").tag(0)
                    ForEach(1...8, id: \.self) { Text("\($0) 名").tag($0) }
                }.onChange(of: builders) { _, count in Task { await model.mutate { $0.accounts[tag]?.customBuilders = count == 0 ? nil : count } } }
                Picker("活动建筑工人", selection: $extraBuilders) {
                    Text("按最近导出识别").tag(-1)
                    Text("未开启").tag(0)
                    Text("额外 1 名").tag(1)
                }.onChange(of: extraBuilders) { _, count in
                    Task { await model.mutate { $0.accounts[tag]?.extraBuilderSlots = count < 0 ? nil : count } }
                }
                Picker("活动研究位", selection: $extraResearchers) {
                    Text("按最近导出识别").tag(-1)
                    Text("未开启").tag(0)
                    Text("额外 1 个").tag(1)
                }.onChange(of: extraResearchers) { _, count in
                    Task { await model.mutate { $0.accounts[tag]?.extraResearchSlots = count < 0 ? nil : count } }
                }
            } header: { Text("工人和研究位") }
            Section {
                if let account = model.database.accounts[tag] {
                    LabeledContent("上次导出", value: account.lastExport.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("大本营", value: account.townHall.map(String.init) ?? "未知")
                    LabeledContent("建筑大师大本营", value: account.builderHall.map(String.init) ?? "未知")
                }
            }
            Section { Button("移除账号与全部提醒", role: .destructive) { confirmDelete = true } }
        }.navigationTitle("管理账号").navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("移除账号后，会取消它的升级提醒。", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("移除账号", role: .destructive) {
                    Task {
                        await model.mutate { database in
                            database.accounts.removeValue(forKey: tag)
                            if database.settings.widgetAccountTag == tag { WidgetAccountSelection.select(nil, in: &database) }
                        }
                        if model.selectedAccount == tag { model.selectedAccount = nil }
                        dismiss()
                    }
                }
            }
    }
}

struct AccountNotificationSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let tag: String

    private var account: Account? { model.database.accounts[tag] }

    var body: some View {
        NavigationStack {
            Form {
                if !model.database.settings.notificationsEnabled {
                    Section {
                        Label("全局「升级完成提醒」已暂停，重新开启后以下设置才会发送通知。", systemImage: "bell.slash")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
                Section {
                    Toggle(isOn: toggleBinding(\.helperCooldowns)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("助手冷却消息")
                            Text("\(CooldownKind.apprentice.title)和\(CooldownKind.assistant.title)同时就绪时，只发送一条提醒")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("toggleHelperCooldowns")
                    Toggle(isOn: toggleBinding(\.clockTowerCooldown)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("时光钟楼冷却消息")
                            Text("建筑大师基地的时光钟楼冷却结束时提醒")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("toggleClockTowerCooldown")
                    Toggle(isOn: toggleBinding(\.builderBaseUpgrades)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("建筑大师基地升级完成消息")
                            Text("控制建筑大师基地与星空实验室的升级完成提醒")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("toggleBuilderBaseUpgrades")
                } header: {
                    if let account {
                        Text("\(account.name) · \(account.tag)")
                    }
                } footer: {
                    Text("家乡的建筑、英雄、实验室与战宠升级完成提醒保持开启。修改后将立即重新同步本地通知。")
                }
            }
            .navigationTitle("管理通知")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func toggleBinding(_ keyPath: WritableKeyPath<AccountNotificationSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { account?.notifications[keyPath: keyPath] ?? true },
            set: { value in
                Task {
                    await model.mutate { database in
                        guard var target = database.accounts[tag] else { return }
                        var settings = target.notifications
                        settings[keyPath: keyPath] = value
                        target.notificationSettings = settings
                        database.accounts[tag] = target
                    }
                }
            }
        )
    }
}

struct WarsView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        List {
            Section {
                Button { Task { await model.refreshOnline(force: true) } } label: {
                    HStack { Label("刷新部落对战数据", systemImage: "arrow.clockwise"); Spacer(); if model.isRefreshing { ProgressView() } }
                }.disabled(model.isRefreshing)
                Text("部落对战信息需要联网查询，升级完成通知按本地数据发送。").font(.caption).foregroundStyle(.secondary)
            }
            if model.database.accounts.isEmpty { ContentUnavailableView("先导入一个村庄", systemImage: "shield", description: Text("将自动查找玩家所属部落及当前对战。")) }
            ForEach(model.database.orderedAccounts) { account in
                Section(account.name) {
                    if let clan = account.clan {
                        LabeledContent("部落", value: clan.name)
                        if let cache = model.database.wars[clan.tag] {
                            if let war = cache.war, war.end > Date() {
                                VStack(alignment: .leading, spacing: 14) {
                                    Label(war.title + (war.state == "preparation" ? " · 准备日" : " · 战斗日"), systemImage: "shield.lefthalf.filled").font(.headline)
                                    Text("\(war.ours)  vs  \(war.theirs)").font(.subheadline)
                                    Text("★ \(war.oursStars)  :  \(war.theirsStars) ★").font(.title.bold()).foregroundStyle(AppPalette.accent)
                                    LabeledContent("结束时间", value: war.end.formatted(date: .abbreviated, time: .shortened))
                                    if let left = war.attacksLeft(for: account.tag) { LabeledContent("剩余进攻（上次查询）", value: "\(left) 次") }
                                    else { Text("该账号不在出战名单中").font(.caption).foregroundStyle(.secondary) }
                                }.padding(.vertical, 6)
                            }
                            if !cache.note.isEmpty { Text(cache.note).font(.caption).foregroundStyle(.secondary) }
                            if cache.fetched > Date.distantPast { Text("查询于 " + cache.fetched.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(.secondary) }
                        } else { Text("等待查询部落对战记录").foregroundStyle(.secondary) }
                    } else { Text("尚未查询到部落").foregroundStyle(.secondary) }
                    if let error = account.networkError { Text(error).font(.caption).foregroundStyle(.orange) }
                }
            }
        }.navigationTitle("部落对战").refreshable { await model.refreshOnline(force: true) }
    }
}

struct GuideView: View {
    var body: some View {
        List {
            Section("1 · 首次设置") {
                Text("首次打开时，允许「COC小助手」发送通知。在设置页点击「5 秒后发送测试通知」，返回桌面或锁屏验证。若之前拒绝，请到系统通知设置开启。")
            }
            Section("2 · 导入村庄") {
                Text("部落冲突 → 设置 → 更多设置 → 数据导出 → 复制。回到本应用，点击右上角 +，再点「读取剪贴板并导入」。已有村庄可直接点卡片上的「同步」，读取剪贴板后立即更新。")
            }
            Section("3 · 添加桌面卡片") {
                Text("长按 iPhone 主屏幕空白处，添加小组件并搜索「COC 小助手」。先添加「当前账号」卡片，回到应用首页切换账号即可同步桌面。支持小、中、大三种尺寸。")
                Text("在游戏中复制数据导出后，点击小组件的任意位置，会打开应用并读取剪贴板中的 JSON，按数据里的村庄标签导入或更新。小组件不再打开单项升级详情；若系统询问，请允许粘贴。")
                Text("需要为各张卡片分别指定账号时，添加「自选账号」卡片，长按编辑「村庄账号」。可选择具体村庄、跟随应用或全部村庄。账号列表异常时，打开「小组件共享检查」查看主应用与扩展的状态。")
            }
            Section("4 · 关闭游戏后自动导入") {
                Text("先在游戏里复制一份新的数据导出。打开「快捷指令」→ 自动化 → App → 选择部落冲突 → 关闭时 → 立即运行。添加「获取剪贴板」，再添加本应用的「导入部落冲突数据」，将剪贴板结果传入「村庄数据」。")
                Text("自动化只能导入你已复制的数据，无法替你在游戏内点击数据导出。首次运行时按系统提示允许访问。")
            }
            Section("通知与时间") {
                Text("升级完成提醒是 iOS 本地通知，不需要后台持续运行或网络。开启专注模式、通知摘要或关闭声音时，提醒的显示与声音服从系统设置。")
                Text("账号很多、超过通知队列容量时，会优先安排最近 60 条；打开应用、快捷指令导入和系统允许的后台刷新会补排后续提醒。后台刷新不保证准时执行。")
                Text("升级倒计时显示天、小时、分、秒；冷却仅显示累计小时、分、秒。iOS 18 及以上的桌面倒计时使用系统动态时间文本；iOS 17 的更新频率受小组件调度限制。使用宝石、书、锤、时光钟楼或其他未记录加速后，请重新导出同步。")
                Text("首页显示\(CooldownKind.clockTower.title)、\(CooldownKind.apprentice.title)和\(CooldownKind.assistant.title)的冷却倒计时，冷却结束时发送系统通知。提醒依据最近导出，不会推测下一次使用时间；再次使用后请重新导出。")
                Text("设置中的免打扰每天按设备当地时间生效，支持跨午夜。期间到期的提醒不发送、不补发；之后的提醒正常安排。")
            }
        }.navigationTitle("使用指南").navigationBarTitleDisplayMode(.inline)
    }
}
