import WidgetKit
import SwiftUI

struct VillageEntry: TimelineEntry {
    var date: Date
    var database: Database
    var accountTag: String?
    var theme: AppTheme = .elixir
    var style: ProgressStyle = .bars
    var error: String?
    var placeholder = false
}

enum VillageTimeline {
    static func load(identifier: String?, theme: String? = nil, style: String? = nil) -> VillageEntry {
        do {
            let database = try SharedStore.loadShared()
            AssetCache.reset()
            return VillageEntry(date: Date(), database: database, accountTag: WidgetAccountSelection.tag(for: identifier, in: database),
                                theme: theme.flatMap(AppTheme.init(rawValue:)) ?? database.settings.theme,
                                style: style.flatMap(ProgressStyle.init(rawValue:)) ?? database.settings.progress)
        } catch {
            return VillageEntry(date: Date(), database: Database(), accountTag: nil, error: error.localizedDescription)
        }
    }
    static func recordLoad(_ entry: VillageEntry, kind: String, stage: String) {
        let recordedStage = entry.error == nil ? stage : "\(stage)-error"
        SharedStore.recordWidgetRead(accounts: entry.database.accounts.count, kind: kind,
                                     stage: recordedStage, error: entry.error)
    }
    static func recordRequest(kind: String, stage: String) {
        SharedStore.recordWidgetRead(accounts: 0, kind: kind, stage: "\(stage)-starting")
    }
    static func placeholder(kind: String, isPreview: Bool) -> VillageEntry {
        if isPreview {
            var entry = preview
            entry.placeholder = true
            return entry
        }
        var entry = load(identifier: nil)
        entry.placeholder = true
        let stage = entry.error == nil ? "placeholder-data" : "placeholder-error"
        SharedStore.recordWidgetRead(accounts: entry.database.accounts.count, kind: kind,
                                     stage: stage, error: entry.error)
        return entry
    }
    static var preview: VillageEntry {
        let database = PreviewData.database()
        return VillageEntry(date: Date(), database: database, accountTag: database.orderedAccounts.first?.tag)
    }
    static func make(_ initial: VillageEntry) -> Timeline<VillageEntry> {
        let dynamicCountdown: Bool
        if #available(iOS 18.0, *) { dynamicCountdown = true } else { dynamicCountdown = false }
        let dates = WidgetTimelineSchedule.dates(database: initial.database, accountTag: initial.accountTag,
                                                from: initial.date, dynamicCountdown: dynamicCountdown)
        let entries = dates.map { date in
            var entry = initial
            entry.date = date
            return entry
        }
        return Timeline(entries: entries, policy: .after(entries.last?.date ?? initial.date.addingTimeInterval(1800)))
    }
}

struct CurrentVillageProvider: TimelineProvider {
    func placeholder(in context: Context) -> VillageEntry {
        VillageTimeline.placeholder(kind: "current", isPreview: context.isPreview)
    }
    func getSnapshot(in context: Context, completion: @escaping (VillageEntry) -> Void) {
        if context.isPreview { completion(VillageTimeline.preview); return }
        VillageTimeline.recordRequest(kind: "current", stage: "snapshot")
        let entry = VillageTimeline.load(identifier: nil)
        VillageTimeline.recordLoad(entry, kind: "current", stage: "snapshot")
        completion(entry)
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<VillageEntry>) -> Void) {
        VillageTimeline.recordRequest(kind: "current", stage: "timeline")
        let entry = VillageTimeline.load(identifier: nil)
        let timeline = VillageTimeline.make(entry)
        VillageTimeline.recordLoad(entry, kind: "current", stage: "timeline")
        completion(timeline)
    }
}

struct ConfigurableVillageProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> VillageEntry {
        VillageTimeline.placeholder(kind: "configurable", isPreview: context.isPreview)
    }
    func snapshot(for configuration: VillageWidgetIntent, in context: Context) async -> VillageEntry {
        if context.isPreview { return VillageTimeline.preview }
        VillageTimeline.recordRequest(kind: "configurable", stage: "snapshot")
        let entry = load(configuration)
        VillageTimeline.recordLoad(entry, kind: "configurable", stage: "snapshot")
        return entry
    }
    func timeline(for configuration: VillageWidgetIntent, in context: Context) async -> Timeline<VillageEntry> {
        VillageTimeline.recordRequest(kind: "configurable", stage: "timeline")
        let entry = load(configuration)
        let timeline = VillageTimeline.make(entry)
        VillageTimeline.recordLoad(entry, kind: "configurable", stage: "timeline")
        return timeline
    }
    private func load(_ configuration: VillageWidgetIntent) -> VillageEntry {
        VillageTimeline.load(identifier: configuration.account?.id, theme: configuration.theme.rawValue,
                             style: configuration.style.rawValue)
    }
}

struct VillageWidgetView: View {
    let entry: VillageEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        Group {
            if entry.placeholder, !entry.database.accounts.isEmpty {
                WidgetPanel(database: entry.database, accountTag: entry.accountTag, date: entry.date,
                            family: family, theme: entry.theme, style: entry.style).unredacted()
            } else if let error = entry.error {
                VStack(alignment: .leading, spacing: 10) {
                    Label("COC 小助手", systemImage: "hammer.fill").font(.headline)
                    Label("小组件扩展已启动", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                    Text(error).font(.caption).foregroundStyle(.secondary).lineLimit(family == .systemSmall ? 3 : 6)
                }.padding(16)
            } else if entry.placeholder {
                VStack(alignment: .leading, spacing: 10) {
                    Label("COC 小助手", systemImage: "hammer.fill").font(.headline)
                    Text("等待载入村庄").font(.subheadline)
                    Text("先在应用导入数据并选择账号").font(.caption).foregroundStyle(.secondary)
                }.padding(16).unredacted()
            } else {
                WidgetPanel(database: entry.database, accountTag: entry.accountTag, date: entry.date,
                            family: family, theme: entry.theme, style: entry.style)
            }
        }
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
        .containerBackground(for: .widget) { ThemeBackground(theme: entry.theme) }
        .widgetURL(TrackerLink.widgetSync)
    }
}

struct CurrentVillageWidget: Widget {
    let kind = WidgetTimelineRefresh.currentKind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CurrentVillageProvider()) { entry in VillageWidgetView(entry: entry) }
            .configurationDisplayName("COC 小助手 · 当前账号")
            .description("跟随应用首页选择的账号，查看分组升级、加速与冷却。")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}

struct ConfigurableVillageWidget: Widget {
    let kind = WidgetTimelineRefresh.configurableKind
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: VillageWidgetIntent.self, provider: ConfigurableVillageProvider()) { entry in
            VillageWidgetView(entry: entry)
        }
        .configurationDisplayName("COC 小助手 · 自选账号")
        .description("为这张卡片单独选择村庄账号、主题和进度样式。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

@main
struct VillageTrackerWidgets: WidgetBundle {
    var body: some Widget {
        CurrentVillageWidget()
        ConfigurableVillageWidget()
    }
}
