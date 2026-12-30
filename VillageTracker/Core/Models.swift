import Foundation

enum UpgradeCategory: String, Codable, CaseIterable, Identifiable {
    case builder, lab, pets, bb, starlab, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .builder: return "建筑与英雄"
        case .lab: return "实验室"
        case .pets: return "战宠"
        case .bb: return "建筑大师基地"
        case .starlab: return "星空实验室"
        case .other: return "其他升级"
        }
    }
    var symbol: String {
        switch self {
        case .builder: return "hammer.fill"
        case .lab: return "flask.fill"
        case .pets: return "pawprint.fill"
        case .bb: return "wrench.and.screwdriver.fill"
        case .starlab: return "sparkles"
        case .other: return "clock.fill"
        }
    }
}

struct Upgrade: Codable, Identifiable, Equatable {
    var id: String
    var dataID: Int
    var level: Int
    var targetLevel: Int
    var source: String
    var category: UpgradeCategory
    var rawSeconds: Double
    var end: Date
    var duration: Double
    var durationEstimated = true
    var geared = false
    var supercharge = false
    var goblin = false
    var helperAssigned = false
    var helperEnd: Date?
    var helperRecurrent: Bool?

    var name: String { ItemNames.chineseName(for: dataID) ?? ItemNames.englishName(for: dataID) ?? "\(category.title) #\(dataID)" }
    var label: String { supercharge ? "\(name) · 超级充能" : "\(name) → \(targetLevel) 级" }
    func progress(at now: Date) -> Double {
        guard duration > 0 else { return now >= end ? 1 : 0 }
        return min(1, max(0, 1 - end.timeIntervalSince(now) / duration))
    }
    func progressText(at now: Date) -> String {
        let percent = progress(at: now) * 100
        if percent > 0 && percent < 1 { return "<1%" }
        return (durationEstimated ? "≈" : "") + "\(Int(percent))%"
    }
}

enum BoostKind: String, Codable, CaseIterable, Identifiable {
    case builderPotion, builderBite, researchPotion, studySoup, petPotion
    var id: String { rawValue }
    var title: String {
        switch self {
        case .builderPotion: return "建筑工人药水"
        case .builderBite: return "建筑工人大餐"
        case .researchPotion: return "研究药水"
        case .studySoup: return "研究浓汤"
        case .petPotion: return "战宠药水"
        }
    }
    var category: UpgradeCategory {
        switch self {
        case .builderPotion, .builderBite: return .builder
        case .researchPotion, .studySoup: return .lab
        case .petPotion: return .pets
        }
    }
    var extraSpeed: Double {
        switch self {
        case .builderPotion: return 9
        case .builderBite: return 1
        case .researchPotion, .petPotion: return 23
        case .studySoup: return 3
        }
    }
    static func from(exportKey: String) -> BoostKind? {
        let k = exportKey.lowercased()
        let snack = ["snack", "consum", "food", "meal"].contains { k.contains($0) }
        if k.contains("bite") || (k.contains("builder") && snack) { return .builderBite }
        if k.contains("soup") || ((k.contains("lab") || k.contains("research")) && snack) { return .studySoup }
        if k.replacingOccurrences(of: "_", with: "") == "builderboost" || (k.contains("builder") && k.contains("potion")) { return .builderPotion }
        if k.replacingOccurrences(of: "_", with: "") == "labboost" || ((k.contains("research") || k.contains("lab")) && k.contains("potion")) { return .researchPotion }
        if ["petboost", "petsboost"].contains(k.replacingOccurrences(of: "_", with: "")) || (k.contains("pet") && k.contains("potion")) { return .petPotion }
        return nil
    }
}

struct Boost: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var kind: BoostKind
    var start: Date
    var end: Date
    var manual = false
}

struct Helper: Codable, Equatable {
    var level: Int
    var cooldownEnd: Date?
    var cooldownKnown: Bool?
}

struct ClockTower: Codable, Equatable {
    var level: Int
    var cooldownEnd: Date?
    var boostEnd: Date?
}

enum CooldownKind: String, Codable, CaseIterable, Identifiable {
    case clockTower, apprentice, assistant
    var id: String { rawValue }
    var title: String {
        switch self {
        case .clockTower: return "时光钟楼"
        case .apprentice: return "建筑工人学徒"
        case .assistant: return "实验助手"
        }
    }
    var village: String { self == .clockTower ? UpgradeCategory.bb.title : "家乡" }
    var symbol: String {
        switch self {
        case .clockTower: return "clock.badge.checkmark"
        case .apprentice: return "hammer.fill"
        case .assistant: return "flask.fill"
        }
    }
}

struct Cooldown: Identifiable, Equatable {
    var kind: CooldownKind
    var level: Int
    var readyAt: Date
    var availableAt: Date
    var id: String { kind.rawValue }
    // A Clock Tower under construction cannot be used until both timers have ended.
    var effectiveReadyAt: Date { max(readyAt, availableAt) }
}

struct Clan: Codable, Equatable {
    var tag: String
    var name: String
}

struct AccountNotificationSettings: Codable, Equatable {
    var helperCooldowns = true
    var clockTowerCooldown = true
    var builderBaseUpgrades = true

    func allows(upgrade: Upgrade) -> Bool {
        switch upgrade.category {
        case .bb, .starlab: return builderBaseUpgrades
        case .builder, .lab, .pets, .other: return true
        }
    }

    func allows(cooldown: CooldownKind) -> Bool {
        switch cooldown {
        case .apprentice, .assistant: return helperCooldowns
        case .clockTower: return clockTowerCooldown
        }
    }

    var hasMutedOption: Bool {
        !helperCooldowns || !clockTowerCooldown || !builderBaseUpgrades
    }
}

struct Account: Codable, Identifiable, Equatable {
    var tag: String
    var name: String
    var automaticName = true
    var townHall: Int?
    var builderHall: Int?
    var huts = 0
    // Optional for compatibility with snapshots saved before B.O.B. detection.
    var bobUnlocked: Bool?
    var customBuilders: Int?
    var extraBuilderSlots: Int?
    var extraResearchSlots: Int?
    var lastExport: Date
    var updated: Date
    var upgrades: [Upgrade]
    var boosts: [Boost] = []
    var unknownBoosts: [String: Double] = [:]
    var helpers: [String: Helper] = [:]
    var clockTower: ClockTower?
    var clan: Clan?
    var gameName: String?
    var clanChecked: Date?
    var networkError: String?
    var notificationSettings: AccountNotificationSettings?
    var id: String { tag }
    var notifications: AccountNotificationSettings { notificationSettings ?? AccountNotificationSettings() }
    var detectedBuilders: Int { huts + (bobUnlocked == true ? 1 : 0) }
    var builderCount: Int { customBuilders ?? detectedBuilders }
    func active(at date: Date) -> [Upgrade] { upgrades.filter { $0.end > date }.sorted { $0.end < $1.end } }
    func freeBuilders(at date: Date) -> Int {
        max(0, builderCount - active(at: date).filter { $0.category == .builder && !$0.goblin }.count)
    }
    var defaultName: String { townHall.map { "TH\($0) · \(tag.suffix(4))" } ?? tag }
    var cooldowns: [Cooldown] {
        var values: [Cooldown] = []
        if let tower = clockTower, tower.level > 0 {
            let construction = upgrades.filter { $0.dataID == 1000039 }.map(\.end).max() ?? lastExport
            values.append(Cooldown(kind: .clockTower, level: tower.level, readyAt: tower.cooldownEnd ?? lastExport, availableAt: construction))
        } else if let remaining = unknownBoosts["clocktower_cooldown"], remaining > 0 {
            // Version 1.0 stored this field as an unknown boost. Migrate it without
            // requiring users to re-import an otherwise unchanged snapshot.
            values.append(Cooldown(kind: .clockTower, level: 1, readyAt: lastExport.addingTimeInterval(remaining), availableAt: lastExport))
        }
        for kind in [CooldownKind.apprentice, .assistant] {
            if let helper = helpers[kind.rawValue], helper.level > 0 {
                values.append(Cooldown(kind: kind, level: helper.level, readyAt: helper.cooldownEnd ?? lastExport, availableAt: lastExport))
            }
        }
        return values
    }
}

enum AppTheme: String, CaseIterable, Codable, Identifiable {
    case elixir, clash, royal, glass, mono, graphite
    var id: String { rawValue }
    var title: String {
        switch self {
        case .elixir: return "圣水之夜"
        case .clash: return "部落经典"
        case .royal: return "皇家金"
        case .glass: return "液态玻璃"
        case .mono: return "极简单色"
        case .graphite: return "石墨"
        }
    }
}

enum ProgressStyle: String, CaseIterable, Codable, Identifiable {
    case bars, rings, grid, blocks, tubes, timeline, heat
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bars: return "进度条"
        case .rings: return "圆环"
        case .grid: return "卡片网格"
        case .blocks: return "分段格"
        case .tubes: return "能量管"
        case .timeline: return "时间线"
        case .heat: return "热度条"
        }
    }
}

enum AppAppearance: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

struct Settings: Codable, Equatable {
    var theme: AppTheme = .elixir
    var progress: ProgressStyle = .bars
    var notificationsEnabled = true
    var warAlertMinutes = 30
    var confirmImport = true
    // Optional so databases made before account-following widgets still decode.
    var widgetAccountTag: String?
    var appearance: AppAppearance?
    var quietHours: QuietHours?
    var appAppearance: AppAppearance { appearance ?? .system }
    var notificationQuietHours: QuietHours { quietHours ?? QuietHours() }
}

struct War: Codable, Equatable {
    var clanTag: String
    var type: String
    var state: String
    var start: Date
    var end: Date
    var ours: String
    var theirs: String
    var oursStars: Int
    var theirsStars: Int
    var attacksPerMember: Int
    var members: [String: Int]
    var title: String { type == "cwl" ? "部落对战联赛" : type == "friendly" ? "部落友谊战" : "部落对战" }
    func attacksLeft(for tag: String) -> Int? { members[tag].map { max(0, attacksPerMember - $0) } }
}

struct WarCache: Codable, Equatable {
    var fetched: Date
    var war: War?
    var note: String
}

struct Database: Codable, Equatable {
    var version = 1
    var accounts: [String: Account] = [:]
    // Only needed if an account is removed before the first App Group connection.
    var pendingRemovals: Set<String>?
    var settings = Settings()
    var wars: [String: WarCache] = [:]
    var orderedAccounts: [Account] {
        accounts.values.sorted {
            if $0.townHall != $1.townHall { return ($0.townHall ?? 0) > ($1.townHall ?? 0) }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}

enum TrackerError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

enum DisplayTime {
    static func remaining(until date: Date, now: Date = Date(), finishedText: String = "已完成", showsDays: Bool = true) -> String {
        let seconds = date.timeIntervalSince(now)
        guard seconds.isFinite, seconds > 0 else { return finishedText }
        let total = Int(min(ceil(seconds), 315_360_000))
        if !showsDays {
            return String(format: "%02d小时 %02d分 %02d秒", total / 3600, total % 3600 / 60, total % 60)
        }
        return String(format: "%d天 %02d小时 %02d分 %02d秒", total / 86400, total % 86400 / 3600, total % 3600 / 60, total % 60)
    }
}
