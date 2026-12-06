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
                Text("默认随系统在浅色和深色之间切换。桌面卡片可单独设置主题。")
                    .font(.caption).foregroundStyle(.secondary)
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
                } label: { Label(testing ? "正在安排…" : "5 秒后发送测试通知", systemImage: "bell.badge") }.disabled(testing)
                Button("打开系统通知设置") { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) }
                Toggle("快捷指令导入成功提醒", isOn: setting(\.confirmImport))
            } header: { Text("系统通知") } footer: {
                Text("提醒会预先交给 iOS 调度，应用关闭后也可送达。请在系统设置允许通知、声音和横幅；若启用专注模式或通知摘要，显示时间可能受系统设置影响。")
            }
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
            } header: { Text("免打扰时间段") } footer: {
                Text("按设备当地时间每天生效，可跨午夜。期间不发送升级、冷却、战争、导入或测试通知；已到期提醒不补发，之后的提醒正常安排。开始与结束相同表示全天免打扰。")
            }
            Section("桌面小组件") {
                Picker("当前桌面账号", selection: Binding(get: { model.database.settings.widgetAccountTag }, set: { tag in
                    Task { await model.selectAccount(tag) }
                })) {
                    Text("全部村庄").tag(String?.none)
                    ForEach(model.database.orderedAccounts) { account in Text(account.name).tag(Optional(account.tag)) }
                }
                Text("「当前账号」卡片跟随首页选择。需要为不同卡片分别指定账号时，添加「自选账号」卡片。")
                    .font(.caption).foregroundStyle(.secondary)
                NavigationLink { ThemeSelectionView() } label: {
                    LabeledContent("主题与卡片风格", value: model.theme.title)
                }.accessibilityIdentifier("themeSelection")
                Picker("进度样式", selection: setting(\.progress)) {
                    ForEach(ProgressStyle.allCases) { Text($0.title).tag($0) }
                }
                NavigationLink("预览桌面卡片") { WidgetPreviewView() }
                NavigationLink("添加小组件与自动化教程") { GuideView() }
                NavigationLink("小组件共享检查") { WidgetSharingView() }
                if !SharedStore.hasSharedContainer {
                    Text("当前签名未提供 App Group。应用可本地保存，但桌面小组件无法共享账号数据；请按安装说明签名应用和扩展。")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            Section {
                Picker("战争结束前提醒", selection: setting(\.warAlertMinutes)) {
                    Text("关闭").tag(0)
                    ForEach([15, 30, 60, 120], id: \.self) { Text("提前 \($0) 分钟").tag($0) }
                }
                SecureField("备用 RoyaleAPI 代理密钥（可选）", text: $apiKey).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("保存备用密钥") {
                    do { try APIKeyStore.save(apiKey); model.message = "密钥已保存到系统钥匙串。" }
                    catch { model.message = error.localizedDescription }
                }
                Button("刷新游戏资料、战争与图标") { Task { await model.refreshOnline(force: true) } }.disabled(model.isRefreshing)
                if model.isRefreshing { HStack { ProgressView(); Text("正在更新资料…").font(.caption) } }
            } header: { Text("战争与游戏资料") } footer: {
                Text("升级提醒无需联网。战争信息和物品图片来自 ClashKing；可选密钥通过 RoyaleAPI 代理访问，密钥需要配置相应代理的 IP 白名单。进攻次数是最近查询的快照。")
            }
            Section("账号") {
                ForEach(model.database.orderedAccounts) { account in
                    NavigationLink { AccountSettingsView(tag: account.tag, embedded: true) } label: {
                        LabeledContent(account.name, value: account.tag)
                    }
                }
                Button("导入其他村庄") { model.showImport = true }
            }
            Section("关于") {
                LabeledContent("COC小助手", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.3.0")
                Text("根据提供的 Scriptable 脚本原生实现。非官方粉丝作品，未获 Supercell 认可。物品图片及游戏资料来自 ClashKing。")
                    .font(.caption).foregroundStyle(.secondary)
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
    @State private var builders = 0
    @State private var extraBuilders = -1
    @State private var extraResearchers = -1
    @State private var confirmDelete = false
    var body: some View {
        Group {
            if embedded { form }
            else { NavigationStack { form.toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } } } }
        }.onAppear {
            name = model.database.accounts[tag]?.name ?? tag
            builders = model.database.accounts[tag]?.customBuilders ?? 0
            extraBuilders = model.database.accounts[tag]?.extraBuilderSlots ?? -1
            extraResearchers = model.database.accounts[tag]?.extraResearchSlots ?? -1
        }
    }
    private var form: some View {
        Form {
            Section("账号名称") {
                TextField("名称", text: $name)
                LabeledContent("玩家标签", value: tag)
                Button("保存名称") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    Task { await model.mutate { $0.accounts[tag]?.name = trimmed; $0.accounts[tag]?.automaticName = false } }
                }
                Button("恢复自动名称") {
                    Task {
                        await model.mutate { database in
                            if var account = database.accounts[tag] { account.automaticName = true; account.name = account.defaultName; database.accounts[tag] = account }
                        }
                        name = model.database.accounts[tag]?.name ?? tag
                    }
                }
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
            } header: { Text("工人和研究位") } footer: {
                Text("自动统计普通工人小屋与 B.O.B.，活动工位单独计入总数。导出中的哥布林标记或同时进行的额外升级可识别活动工位；已开启但暂未使用时可手动设置。人数和通知按最近导出预测，活动结束后重新同步或设为未开启；仍在进行的工作会保留到完成。")
            }
            Section {
                NavigationLink("管理药水、小食与助手") { BoostsView(tag: tag, embedded: true) }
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

struct BoostsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let tag: String
    var embedded = false
    @State private var kind: BoostKind = .builderPotion
    @State private var minutes = 60
    var body: some View {
        Group {
            if embedded { form }
            else { NavigationStack { form.toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } } } }
        }
    }
    private var form: some View {
        Form {
            Section {
                Picker("加成类型", selection: $kind) { ForEach(BoostKind.allCases) { Text($0.title).tag($0) } }
                Stepper("剩余生效时间：\(minutes) 分钟", value: $minutes, in: 5...1440, step: 5)
                Button("从现在添加，并更新完成提醒") {
                    Task {
                        await model.mutate { database in
                            guard var account = database.accounts[tag] else { return }
                            let now = Date()
                            BoostEngine.addManual(kind, seconds: Double(minutes) * 60, now: now, to: &account)
                            database.accounts[tag] = account
                        }
                    }
                }
            } header: { Text("记录游戏中已使用的加成") } footer: {
                Text("这里只调整预测时间，不会在游戏内使用道具。同类加成延长时间，不重复叠加倍率；不同加成沿用原脚本的附加倍率算法。下次导入以游戏导出为准。")
            }
            if let account = model.database.accounts[tag] {
                Section("当前加成") {
                    let active = account.boosts.filter { $0.end > Date() }
                    if active.isEmpty { Text("暂无生效中的加成").foregroundStyle(.secondary) }
                    ForEach(active) { boost in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(boost.kind.title)
                            Text("\(boost.end.formatted(date: .abbreviated, time: .shortened)) 结束 · \(Int(boost.kind.extraSpeed + 1)) 倍速")
                                .font(.caption).foregroundStyle(.secondary)
                            if boost.manual {
                                Button("撤销这条手动记录", role: .destructive) {
                                    Task { await model.mutate { database in
                                        guard var account = database.accounts[tag] else { return }
                                        account.boosts.removeAll { $0.id == boost.id }
                                        BoostEngine.recompute(&account)
                                        database.accounts[tag] = account
                                    } }
                                }.font(.caption)
                            }
                        }
                    }
                }
                Section("助手") {
                    ForEach(["apprentice", "assistant", "alchemist"], id: \.self) { key in
                        if let helper = account.helpers[key] {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(helperName(key)) · \(helper.level) 级")
                                Text(helper.cooldownEnd.map { $0 > Date() ? "冷却至 " + $0.formatted(date: .abbreviated, time: .shortened) : "冷却已结束" } ?? "未检测到冷却")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Text("助手加速只计算导出中已开始的工作时段，不预先假设下一次自动工作。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !account.unknownBoosts.isEmpty {
                    Section("未识别的导出加成") {
                        ForEach(account.unknownBoosts.keys.sorted(), id: \.self) { Text($0).font(.caption) }
                        Text("这些加成尚未计入完成时间，实际进度请以游戏为准。") .font(.caption).foregroundStyle(.orange)
                    }
                }
            }
        }.navigationTitle("药水与助手").navigationBarTitleDisplayMode(.inline)
    }
    private func helperName(_ key: String) -> String { key == "apprentice" ? "建筑学徒" : key == "assistant" ? "实验室助手" : "炼金术士" }
}

struct WarsView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        List {
            Section {
                Button { Task { await model.refreshOnline(force: true) } } label: {
                    HStack { Label("刷新战争数据", systemImage: "arrow.clockwise"); Spacer(); if model.isRefreshing { ProgressView() } }
                }.disabled(model.isRefreshing)
                Text("战争信息联网查询；升级完成通知仍按本地数据独立运行。") .font(.caption).foregroundStyle(.secondary)
            }
            if model.database.accounts.isEmpty { ContentUnavailableView("先导入一个村庄", systemImage: "shield", description: Text("将自动查找玩家所属部落及当前战争。")) }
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
                        } else { Text("等待查询战争记录").foregroundStyle(.secondary) }
                    } else { Text("尚未查询到部落").foregroundStyle(.secondary) }
                    if let error = account.networkError { Text(error).font(.caption).foregroundStyle(.orange) }
                }
            }
        }.navigationTitle("部落战争").refreshable { await model.refreshOnline(force: true) }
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
                Text("长按 iPhone 主屏幕空白处，添加小组件并搜索「COC小助手」。先添加「当前账号」卡片，回到应用首页切换账号即可同步桌面。支持小、中、大三种尺寸。")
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
                Text("首页显示时光钟楼、建筑学徒和研究助手的冷却倒计时，冷却结束时发送系统通知。提醒依据最近导出，不会推测下一次使用时间；再次使用后请重新导出。")
                Text("设置中的免打扰每天按设备当地时间生效，支持跨午夜。期间到期的提醒不发送、不补发；之后的提醒正常安排。")
            }
        }.navigationTitle("使用指南").navigationBarTitleDisplayMode(.inline)
    }
}
