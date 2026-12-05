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
    static func load(identifier: String?, theme: String? = nil, style: String? = nil, kind: String, stage: String) -> VillageEntry {
        do {
            let database = try SharedStore.loadShared()
            SharedStore.recordWidgetRead(accounts: database.accounts.count, kind: kind, stage: stage)
            return VillageEntry(date: Date(), database: database, accountTag: WidgetAccountSelection.tag(for: identifier, in: database),
                                theme: theme.flatMap(AppTheme.init(rawValue:)) ?? database.settings.theme,
                                style: style.flatMap(ProgressStyle.init(rawValue:)) ?? database.settings.progress)
        } catch {
            return VillageEntry(date: Date(), database: Database(), accountTag: nil, error: error.localizedDescription)
        }
    }
    static var placeholder: VillageEntry {
        VillageEntry(date: Date(), database: Database(), accountTag: nil, placeholder: true)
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
    func placeholder(in context: Context) -> VillageEntry { VillageTimeline.placeholder }
    func getSnapshot(in context: Context, completion: @escaping (VillageEntry) -> Void) {
        completion(context.isPreview ? VillageTimeline.preview : VillageTimeline.load(identifier: nil, kind: "current", stage: "snapshot"))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<VillageEntry>) -> Void) {
        completion(VillageTimeline.make(VillageTimeline.load(identifier: nil, kind: "current", stage: "timeline")))
    }
}

struct ConfigurableVillageProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> VillageEntry { VillageTimeline.placeholder }
    func snapshot(for configuration: VillageWidgetIntent, in context: Context) async -> VillageEntry {
        context.isPreview ? VillageTimeline.preview : load(configuration, stage: "snapshot")
    }
    func timeline(for configuration: VillageWidgetIntent, in context: Context) async -> Timeline<VillageEntry> {
        VillageTimeline.make(load(configuration, stage: "timeline"))
    }
    private func load(_ configuration: VillageWidgetIntent, stage: String) -> VillageEntry {
        VillageTimeline.load(identifier: configuration.account?.id, theme: configuration.theme.rawValue,
                             style: configuration.style.rawValue, kind: "configurable", stage: stage)
    }
}

struct VillageWidgetView: View {
    let entry: VillageEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        Group {
            if entry.placeholder {
                VStack(alignment: .leading, spacing: 10) {
                    Label("COC小助手", systemImage: "hammer.fill").font(.headline)
                    Text("等待载入村庄").font(.subheadline)
                    Text("先在应用导入数据并选择账号").font(.caption).foregroundStyle(.secondary)
                }.padding(16).unredacted()
            } else if let error = entry.error {
                VStack(alignment: .leading, spacing: 10) {
                    Label("COC小助手", systemImage: "hammer.fill").font(.headline)
                    Label("小组件扩展已启动", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
                    Text(error).font(.caption).foregroundStyle(.secondary).lineLimit(family == .systemSmall ? 3 : 6)
                }.padding(16)
            } else {
                WidgetPanel(database: entry.database, accountTag: entry.accountTag, date: entry.date,
                            family: family, theme: entry.theme, style: entry.style)
            }
        }
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
        .containerBackground(for: .widget) { entry.theme.gradient }
        .widgetURL(entry.error != nil ? URL(string: "rapsvillagetracker://sharing") :
                    entry.database.accounts.isEmpty ? URL(string: "rapsvillagetracker://import") :
                    TrackerLink.account(entry.accountTag ?? entry.database.orderedAccounts.first?.tag ?? ""))
    }
}

struct CurrentVillageWidget: Widget {
    let kind = "VillageTrackerCurrentV2"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CurrentVillageProvider()) { entry in VillageWidgetView(entry: entry) }
            .configurationDisplayName("COC小助手 · 当前账号")
            .description("跟随应用首页选择的账号，查看分组升级、加速与冷却。")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}

struct ConfigurableVillageWidget: Widget {
    let kind = "VillageTrackerConfiguredV2"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: VillageWidgetIntent.self, provider: ConfigurableVillageProvider()) { entry in
            VillageWidgetView(entry: entry)
        }
        .configurationDisplayName("COC小助手 · 自选账号")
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
