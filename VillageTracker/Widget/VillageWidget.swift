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
    var source: DatabaseStore.WidgetSnapshot.Source = .shared
}

enum VillageTimeline {
    static func load(identifier: String?, theme: String? = nil, style: String? = nil, placeholder: Bool = false) -> VillageEntry {
        do {
            let snapshot = try SharedStore.loadWidgetSnapshot()
            let database = snapshot.database
            if (placeholder || snapshot.source == .backup),
               !WidgetAccountSelection.canDisplayFallback(for: identifier, in: database) {
                return VillageEntry(date: Date(), database: Database(), accountTag: nil, source: .missing)
            }
            AssetCache.reset()
            return VillageEntry(date: Date(), database: database, accountTag: WidgetAccountSelection.tag(for: identifier, in: database),
                                theme: theme.flatMap(AppTheme.init(rawValue:)) ?? database.settings.theme,
                                style: style.flatMap(ProgressStyle.init(rawValue:)) ?? database.settings.progress,
                                placeholder: placeholder, source: snapshot.source)
        } catch {
            return VillageEntry(date: Date(), database: Database(), accountTag: nil, error: error.localizedDescription, source: .missing)
        }
    }
    static func recordLoad(_ entry: VillageEntry, kind: String, stage: String, revision: Data? = nil) {
        let recordedStage: String
        switch entry.source {
        case .missing: recordedStage = entry.error == nil ? "\(stage)-missing" : "\(stage)-error"
        case .backup: recordedStage = "\(stage)-backup"
        case .shared: recordedStage = entry.placeholder ? "placeholder-data" : stage
        }
        SharedStore.recordWidgetRead(accounts: entry.database.accounts.count, kind: kind,
                                     stage: recordedStage, error: entry.error, revision: revision)
    }
    static func recordRequest(kind: String, stage: String) {
        SharedStore.recordWidgetRead(accounts: 0, kind: kind, stage: "\(stage)-starting")
    }
    static func placeholder(kind: String, context: TimelineProviderContext) -> VillageEntry {
        if context.isPreview {
            var entry = preview
            entry.placeholder = true
            return entry
        }
        let identifier = kind == "configurable"
            ? SharedStore.placeholderAccount(family: context.family.rawValue)
            : WidgetAccountSelection.currentID
        let entry = load(identifier: identifier, placeholder: true)
        recordLoad(entry, kind: kind, stage: "placeholder")
        return entry
    }
    static var preview: VillageEntry {
        let database = PreviewData.database()
        return VillageEntry(date: Date(), database: database, accountTag: database.orderedAccounts.first?.tag)
    }
    static func make(_ initial: VillageEntry, configurable: Bool = false) -> Timeline<VillageEntry> {
        let dynamicCountdown: Bool
        if #available(iOS 18.0, *) { dynamicCountdown = true } else { dynamicCountdown = false }
        let dates = WidgetTimelineSchedule.dates(database: initial.database, accountTag: initial.accountTag,
                                                from: initial.date, dynamicCountdown: dynamicCountdown,
                                                recovering: initial.source != .shared)
        let entries = dates.map { date in
            var entry = initial
            entry.date = date
            return entry
        }
        let nextRead = WidgetTimelineSchedule.reloadDate(from: initial.date, lastEntry: dates.last, configurable: configurable)
        return Timeline(entries: entries, policy: .after(nextRead))
    }
}

struct CurrentVillageProvider: TimelineProvider {
    func placeholder(in context: Context) -> VillageEntry {
        VillageTimeline.placeholder(kind: "current", context: context)
    }
    func getSnapshot(in context: Context, completion: @escaping (VillageEntry) -> Void) {
        if context.isPreview { completion(VillageTimeline.preview); return }
        VillageTimeline.recordRequest(kind: "current", stage: "snapshot")
        let entry = VillageTimeline.load(identifier: WidgetAccountSelection.currentID)
        VillageTimeline.recordLoad(entry, kind: "current", stage: "snapshot")
        completion(entry)
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<VillageEntry>) -> Void) {
        VillageTimeline.recordRequest(kind: "current", stage: "timeline")
        let entry = VillageTimeline.load(identifier: WidgetAccountSelection.currentID)
        let timeline = VillageTimeline.make(entry)
        VillageTimeline.recordLoad(entry, kind: "current", stage: "timeline")
        completion(timeline)
    }
}

struct ConfigurableVillageProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> VillageEntry {
        VillageTimeline.placeholder(kind: "configurable", context: context)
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
        // Editing or adding another card on the Home Screen does not launch
        // the app. Discard an obsolete hint until the next full configuration query.
        let family = context.family.rawValue
        if let saved = SharedStore.placeholderAccount(family: family), saved != configuration.selectedIdentifier {
            SharedStore.setPlaceholderAccount(nil, family: family)
        }
        let entry = load(configuration)
        let timeline = VillageTimeline.make(entry, configurable: true)
        // Confirm the data used for these entries, never a second disk read
        // that might already contain the next import.
        let revision = WidgetTimelineRead.revision(
            family: family, identifier: configuration.selectedIdentifier ?? WidgetAccountSelection.currentID,
            database: entry.database
        )
        VillageTimeline.recordLoad(entry, kind: "configurable", stage: "timeline", revision: revision)
        return timeline
    }
    private func load(_ configuration: VillageWidgetIntent) -> VillageEntry {
        VillageTimeline.load(identifier: configuration.selectedIdentifier ?? WidgetAccountSelection.currentID,
                             theme: configuration.theme.rawValue, style: configuration.style.rawValue)
    }
}

struct VillageWidgetView: View {
    let entry: VillageEntry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        Group {
            if entry.source == .missing {
                VStack(alignment: .leading, spacing: 10) {
                    Label("COC小助手", systemImage: "hammer.fill").font(.headline)
                    Label("轻点同步村庄", systemImage: "arrow.triangle.2.circlepath").font(.subheadline)
                    if let error = entry.error {
                        Text(error).font(.caption).lineLimit(family == .systemSmall ? 2 : 5)
                    }
                }.padding(16).foregroundStyle(entry.theme.foreground).unredacted()
            } else if entry.placeholder {
                WidgetPanel(database: entry.database, accountTag: entry.accountTag, date: entry.date,
                            family: family, theme: entry.theme, style: entry.style).unredacted()
            } else {
                WidgetPanel(database: entry.database, accountTag: entry.accountTag, date: entry.date,
                            family: family, theme: entry.theme, style: entry.style)
            }
        }
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
        .containerBackground(for: .widget) { ThemeBackground(theme: entry.theme) }
        .widgetURL(entry.source == .missing ? TrackerLink.widgetRecovery : TrackerLink.widgetSync)
    }
}

struct CurrentVillageWidget: Widget {
    let kind = WidgetTimelineRefresh.currentKind
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CurrentVillageProvider()) { entry in VillageWidgetView(entry: entry) }
            .configurationDisplayName("COC小助手 · 当前账号")
            .description("跟随应用首页选择的账号，查看分组升级、加速与冷却。")
            .supportedFamilies(WidgetTimelineRefresh.families)
            .contentMarginsDisabled()
    }
}

struct ConfigurableVillageWidget: Widget {
    let kind = WidgetTimelineRefresh.configurableKind
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: VillageWidgetIntent.self, provider: ConfigurableVillageProvider()) { entry in
            VillageWidgetView(entry: entry)
        }
        .configurationDisplayName("COC小助手 · 自选账号")
        .description("为这张卡片单独选择村庄账号、主题和进度样式。")
        .supportedFamilies(WidgetTimelineRefresh.families)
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
