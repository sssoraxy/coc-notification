import AppIntents
import WidgetKit

enum WidgetTimelineRefresh {
    static let currentKind = "VillageTrackerCurrentV2"
    static let configurableKind = "VillageTrackerConfiguredV2"
    static let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]

    static func reloadAllWidgets() {
        // Invalidate both kinds in a single request after the shared write.
        WidgetCenter.shared.reloadAllTimelines()
    }

    private typealias Card = (family: Int, identifier: String?)
    @MainActor private static var configurationLookup: Task<Void, Never>?

    @MainActor
    static func restoreConfiguredWidgets(since requestedAt: Date, database: Database) async {
        // A slow query can still restore placeholder hints, but must not hold
        // up a retry or a Shortcut. Only the latest query may publish hints.
        guard !Task.isCancelled else { return }
        configurationLookup?.cancel()
        var cards: [Card]?
        configurationLookup = Task { cards = await rememberConfiguredAccounts() }
        try? await Task.sleep(for: .seconds(2))
        guard !Task.isCancelled else { return }
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        if let cards, let read = SharedStore.lastWidgetRead(kind: "configurable"),
           read.confirmsConfiguredTimeline(since: requestedAt, build: build, database: database, cards: cards) { return }
        WidgetCenter.shared.reloadTimelines(ofKind: configurableKind)
        // WidgetKit may still be registering the extension on the first query.
        if cards?.isEmpty == true { configurationLookup = Task { _ = await rememberConfiguredAccounts() } }
    }

    @MainActor
    private static func rememberConfiguredAccounts() async -> [Card] {
        let installed: [WidgetInfo]? = await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                continuation.resume(returning: try? result.get())
            }
        }
        guard !Task.isCancelled, let installed else { return [] }
        let cards: [Card] = installed.filter { $0.kind == configurableKind }.map { card in
            (card.family.rawValue, card.widgetConfigurationIntent(of: VillageWidgetIntent.self)?.selectedIdentifier)
        }
        guard !cards.isEmpty else { return [] }
        let accounts = WidgetAccountSelection.placeholderAccounts(cards)
        for family in families {
            SharedStore.setPlaceholderAccount(accounts[family.rawValue], family: family.rawValue)
        }
        return cards
    }
}

struct VillageEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "村庄账号"
    static let defaultQuery = VillageQuery()
    var id: String
    var name: String
    static let current = VillageEntity(id: WidgetAccountSelection.currentID, name: "跟随应用当前账号")
    static let all = VillageEntity(id: WidgetAccountSelection.allID, name: "全部村庄")
    var displayRepresentation: DisplayRepresentation {
        let subtitle = id == Self.current.id ? "在应用首页切换账号" : id == Self.all.id ? "显示所有已添加账号" : id
        return DisplayRepresentation(title: "\(name)", subtitle: "\(subtitle)")
    }
}
struct VillageQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [VillageEntity] {
        let options = Self.accounts()
        return identifiers.map { id in options.first { $0.id == id } ?? VillageEntity(id: id, name: "已移除的村庄") }
    }
    func suggestedEntities() async throws -> [VillageEntity] {
        Self.accounts()
    }
    func entities(matching string: String) async throws -> [VillageEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return Self.accounts().filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query) }
    }
    func defaultResult() async -> VillageEntity? { .current }
    static func accounts() -> [VillageEntity] {
        do {
            let database = try SharedStore.loadWidgetSnapshot().database
            SharedStore.recordWidgetQuery(accounts: database.accounts.count)
            return [.current, .all] + database.orderedAccounts.map { VillageEntity(id: $0.tag, name: $0.name) }
        } catch {
            SharedStore.recordWidgetQuery(accounts: 0, error: error.localizedDescription)
            return [.current, .all]
        }
    }
}

// WidgetKit can lose an AppEntity while restoring an intent in the extension.
// Store the tag as the option value and use the village name only for display.
struct VillageAccountOptions: DynamicOptionsProvider {
    func results() async throws -> IntentItemCollection<String> {
        let items = VillageQuery.accounts().map { entry -> IntentItem<String> in
            IntentItem(entry.id, title: "\(entry.name)", subtitle: entry.displayRepresentation.subtitle)
        }
        return IntentItemCollection(sections: [IntentItemSection(items: items)])
    }
}

enum WidgetThemeChoice: String, AppEnum {
    case automatic, elixir, clash, royal, glass, mono, graphite
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "主题"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "跟随应用", .elixir: "圣水之夜", .clash: "部落经典", .royal: "皇家金", .glass: "液态玻璃", .mono: "极简单色", .graphite: "石墨"
    ]
}
enum WidgetStyleChoice: String, AppEnum {
    case automatic, bars, rings, grid, blocks, tubes, timeline, heat
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "进度样式"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .automatic: "跟随应用", .bars: "进度条", .rings: "圆环", .grid: "卡片网格", .blocks: "分段格", .tubes: "能量管", .timeline: "时间线", .heat: "热度条"
    ]
}

struct VillageWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "COC小助手卡片"
    static var description = IntentDescription("选择已导入的村庄或「全部村庄」，并设置卡片外观。")
    // Keep the old parameter for previously installed widgets that still resolve it.
    @Parameter(title: "原村庄账号") var account: VillageEntity?
    @Parameter(title: "村庄账号", optionsProvider: VillageAccountOptions()) var accountID: String?
    @Parameter(title: "主题", default: .automatic) var theme: WidgetThemeChoice
    @Parameter(title: "进度样式", default: .automatic) var style: WidgetStyleChoice
    var selectedIdentifier: String? {
        if let accountID, !accountID.isEmpty { return accountID }
        return account?.id
    }
    static var parameterSummary: some ParameterSummary {
        Summary {
            \.$accountID
            \.$theme
            \.$style
        }
    }
}
