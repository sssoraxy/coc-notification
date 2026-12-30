import SwiftUI
import WidgetKit
#if canImport(UIKit)
import UIKit
private typealias WidgetPlatformFont = UIFont
#else
import AppKit
private typealias WidgetPlatformFont = NSFont
#endif

struct WidgetPanel: View {
    let database: Database
    let accountTag: String?
    let date: Date
    let family: WidgetFamily
    let theme: AppTheme
    let style: ProgressStyle
    var preview = false
    @Environment(\.widgetRenderingMode) private var renderingMode
    private var accounts: [Account] {
        accountTag.flatMap { database.accounts[$0] }.map { [$0] } ?? database.orderedAccounts
    }
    private var items: [WidgetUpgradeItem] {
        WidgetListPlan.items(accounts: accounts, at: date)
    }
    private var singleAccount: Account? { accounts.count == 1 ? accounts.first : nil }
    private var cooldowns: [Cooldown] { singleAccount?.cooldowns ?? [] }
    private var war: War? {
        guard let clan = singleAccount?.clan, let war = database.wars[clan.tag]?.war, war.end > date else { return nil }
        return war
    }
    private var padding: CGFloat { family == .systemSmall ? 13 : 12 }
    private var headerHeight: CGFloat { family == .systemLarge ? 40 : 32 }

    var body: some View {
        GeometryReader { geometry in
            let headers = headerLayouts(width: max(0, geometry.size.width - padding * 2))
            let sections = plan(height: geometry.size.height, headers: headers)
            VStack(alignment: .leading, spacing: family == .systemSmall ? 7 : 5) {
                header
                if accounts.isEmpty {
                    empty
                } else if family == .systemSmall {
                    small
                } else if items.isEmpty {
                    Spacer(minLength: 0)
                    Label("当前没有进行中的升级", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(theme.readyColor)
                    Spacer(minLength: 0)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: 2.5) {
                                if let layout = headers[section.category] { sectionHeader(section, layout: layout) }
                                if style == .grid {
                                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                                        ForEach(section.items) { tile($0) }
                                    }
                                } else {
                                    VStack(spacing: 2.5) {
                                        ForEach(section.items) { row($0, panelWidth: geometry.size.width) }
                                    }
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                if !accounts.isEmpty, family != .systemSmall {
                    if family == .systemLarge { cooldownRows; warRow }
                }
            }.padding(padding).frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                .transaction { $0.animation = nil }
        }.foregroundStyle(theme.foreground)
    }

    private func plan(height: CGFloat, headers: [UpgradeCategory: WidgetSectionHeaderLayout]) -> [WidgetUpgradeSection] {
        let large = family == .systemLarge
        let cooldownHeight: CGFloat = large && !cooldowns.isEmpty ? 35 : 0
        let warHeight: CGFloat = large && war != nil ? 19 : 0
        let reserve: CGFloat = padding * 2 + headerHeight + 9 + cooldownHeight + warHeight
        let availableHeight = max(0, Double(height - reserve))
        return WidgetListPlan.sections(accounts: accounts, at: date, availableHeight: availableHeight,
                                       maximumRows: style == .grid ? 8 : 11,
                                       sectionExtraHeights: headers.mapValues(\.extraHeight),
                                       rowHeight: style == .grid ? 41 : Double(theme.widgetRowHeight + 2.5),
                                       sectionHeight: style == .grid ? 13.5 : 16, columns: style == .grid ? 2 : 1)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 6) {
            ThemeEmblem(theme: theme, size: family == .systemSmall ? 23 : 28)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("COC小助手").font(.system(size: 8, weight: .semibold, design: theme.fontDesign)).foregroundStyle(theme.secondaryForeground)
                Text(singleAccount?.name ?? "全部村庄 · \(accounts.count) 个账号")
                    .font(.system(size: family == .systemLarge ? 17 : 13, weight: .bold, design: theme.fontDesign)).lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            if family != .systemSmall {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(preview ? "布局预览" : syncText).font(.system(size: 8, weight: .medium))
                        .foregroundStyle(theme.secondaryForeground).padding(.horizontal, 7).padding(.vertical, 3)
                        .background(theme.foreground.opacity(0.07), in: ThemePanelShape(theme: theme, cornerRadius: 10))
                    Text("\(items.count) 项升级中").font(.system(size: 8, design: theme.fontDesign)).foregroundStyle(theme.secondaryForeground)
                }
            }
        }.frame(height: headerHeight)
            .overlay(alignment: .bottom) {
                if theme == .mono || theme == .royal {
                    Rectangle().fill(theme.accent.opacity(0.25)).frame(height: 0.7)
                }
            }
    }

    private var syncText: String {
        guard let synced = accounts.map(\.lastExport).min() else { return "未同步" }
        let minutes = max(0, Int(date.timeIntervalSince(synced) / 60))
        if minutes < 1 { return "刚刚同步" }
        if minutes < 60 { return "\(minutes) 分钟前" }
        if minutes < 1440 { return "\(minutes / 60) 小时前" }
        return "\(minutes / 1440) 天前" }

    private func sectionHeader(_ section: WidgetUpgradeSection, layout: WidgetSectionHeaderLayout) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 0) {
                HStack(spacing: 5) {
                    if theme == .graphite {
                        Rectangle().fill(theme.accent).frame(width: 3, height: 8)
                    } else if theme == .royal {
                        Rectangle().fill(theme.accent).frame(width: 4, height: 4).rotationEffect(.degrees(45))
                    }
                    Text(section.category.title).font(.system(size: 9.5, weight: .bold, design: theme.fontDesign))
                        .foregroundStyle(theme.color(for: section.category)).fixedSize()
                    ForEach(layout.rows[0], id: \.self) { index in
                        boostLabel(layout.boosts[index], width: layout.width)
                    }
                }
                Spacer(minLength: 0)
                if let slots = layout.slots {
                    Text(slots)
                        .font(.system(size: 8.5, design: theme.fontDesign)).foregroundStyle(theme.secondaryForeground)
                        .fixedSize().padding(.leading, 5)
                }
            }.frame(height: 12)
            ForEach(Array(layout.rows.indices.dropFirst()), id: \.self) { row in
                HStack(spacing: 0) {
                    HStack(spacing: 5) {
                        ForEach(layout.rows[row], id: \.self) { index in
                            boostLabel(layout.boosts[index], width: layout.width)
                        }
                    }
                    Spacer(minLength: 0)
                }.frame(height: 10.5)
            }
        }
    }

    private func boostLabel(_ label: WidgetBoostLabel, width: CGFloat) -> some View {
        HStack(spacing: 3) {
            if let accountName = label.accountName {
                Text(accountName + " ·").lineLimit(1).layoutPriority(-1)
            }
            Text(label.boost.title).fixedSize()
            CountdownText(end: label.boost.end, finishedText: "已结束", date: date, widget: !preview,
                          showsDays: false, widgetPreview: preview)
                .frame(width: label.countdownWidth, alignment: .leading)
        }.font(.system(size: 8.5, weight: .medium)).foregroundStyle(theme.boostColor)
            .frame(width: min(width, label.width), alignment: .leading)
    }

    private func headerLayouts(width: CGFloat) -> [UpgradeCategory: WidgetSectionHeaderLayout] {
        Dictionary(uniqueKeysWithValues: UpgradeCategory.allCases.map { category in
            let boosts = accounts.flatMap { account in
                account.activeBoosts(for: category, at: date).map { boost in
                    let fallback = DisplayTime.remaining(until: boost.end, now: date, showsDays: false)
                    var countdownWidth = textWidth(fallback, size: 8.5, weight: .medium, digits: true)
                    if #available(iOS 18.0, macOS 15.0, *) {
                        let padded = CountdownFormat.remaining(until: boost.end, at: date, showsDays: false)
                        countdownWidth = max(countdownWidth, textWidth(padded, size: 8.5, weight: .medium, digits: true))
                    }
                    // Use the wider system/static timer so live ticks never change wrapping.
                    countdownWidth += 2
                    let accountName = accounts.count > 1 ? account.name : nil
                    let accountWidth = accountName.map { textWidth($0 + " ·", size: 8.5, weight: .medium) + 3 } ?? 0
                    return WidgetBoostLabel(boost: boost, accountName: accountName, countdownWidth: countdownWidth,
                        width: accountWidth + textWidth(boost.title, size: 8.5, weight: .medium) + 3 + countdownWidth)
                }
            }
            var slots: String?
            if category == .builder || category == .lab {
                let workforce = accounts.map { $0.workSlots(for: category, at: date) }
                slots = "空闲 \(workforce.reduce(0) { $0 + $1.free })/\(workforce.reduce(0) { $0 + $1.total })"
            }
            let markerWidth: CGFloat = theme == .graphite ? 8 : theme == .royal ? 9 : 0
            let headingWidth = textWidth(category.title, size: 9.5, weight: .bold, themed: true) + markerWidth
            let trailingWidth = slots.map { textWidth($0, size: 8.5, weight: .regular, themed: true) } ?? 0
            let researchPair = category == .lab && accounts.contains { $0.activeBoosts(for: .lab, at: date).count > 1 }
            let rows = WidgetHeaderPlan.rows(width: Double(width), headingWidth: Double(headingWidth),
                trailingWidth: Double(trailingWidth), itemWidths: boosts.map { Double($0.width) },
                startBelowHeading: researchPair)
            return (category, WidgetSectionHeaderLayout(boosts: boosts, rows: rows, slots: slots, width: width))
        })
    }

    private func textWidth(_ text: String, size: CGFloat, weight: WidgetPlatformFont.Weight,
                           themed: Bool = false, digits: Bool = false) -> CGFloat {
        var font = digits ? WidgetPlatformFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
                          : WidgetPlatformFont.systemFont(ofSize: size, weight: weight)
        if themed {
            let descriptor = switch theme {
            case .royal: font.fontDescriptor.withDesign(.serif)
            case .graphite: font.fontDescriptor.withDesign(.monospaced)
            case .elixir, .glass: font.fontDescriptor.withDesign(.rounded)
            default: font.fontDescriptor
            }
            if let descriptor {
                #if canImport(UIKit)
                font = WidgetPlatformFont(descriptor: descriptor, size: size)
                #else
                font = WidgetPlatformFont(descriptor: descriptor, size: size) ?? font
                #endif
            }
        }
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private func row(_ pair: WidgetUpgradeItem, panelWidth: CGFloat) -> some View {
        let item = pair.upgrade, color = progressColor(item)
        // Reserve space for long names and levels while keeping countdowns
        // aligned across rows as their digits change.
        let timerWidth = min(136, max(108, panelWidth - 192))
        let compact = timerWidth < 136
        let level = item.supercharge ? " · 充能" : (compact ? "→" : " → ") + String(item.targetLevel)
        return Group {
            HStack(spacing: compact ? 3 : 5) {
                UpgradeIcon(item: item, color: theme == .clash ? Color(hex: 0x785329) : theme.color(for: item.category), size: 16)
                    .overlay {
                        if style == .rings {
                            Circle().trim(from: 0, to: item.progress(at: date)).stroke(color, lineWidth: 1.5).rotationEffect(.degrees(-90))
                        }
                    }
                Text((accounts.count > 1 ? pair.account.name + " · " : "") + item.name + level)
                    .font(.system(size: 11, weight: .semibold, design: theme.fontDesign)).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                percent(item, color: color)
                CountdownText(end: item.end, date: date, widget: !preview, widgetPreview: preview)
                    .font(.system(size: 10, weight: .semibold)).multilineTextAlignment(.trailing)
                    .frame(width: timerWidth, alignment: .trailing)
            }.foregroundStyle(theme.rowForeground).padding(.horizontal, compact ? 5 : 7).padding(.bottom, 3).frame(height: theme.widgetRowHeight)
                .background { ThemeSurface(theme: theme) }
                .overlay(alignment: .bottom) { rowProgress(item, color: color) }
                .clipShape(ThemePanelShape(theme: theme))
        }
            .accessibilityLabel("\(pair.account.name)，\(item.label)，\(DisplayTime.remaining(until: item.end, now: date))")
    }

    private func tile(_ pair: WidgetUpgradeItem) -> some View {
        let item = pair.upgrade, color = progressColor(item)
        return Group {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 3) {
                    Text(item.name + " → \(item.targetLevel)").font(.system(size: 10, weight: .semibold, design: theme.fontDesign))
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    percent(item, color: color)
                }
                CountdownText(end: item.end, date: date, widget: !preview, widgetPreview: preview).font(.system(size: 8.5, weight: .medium))
            }.foregroundStyle(theme.rowForeground).padding(5.5).frame(maxWidth: .infinity, alignment: .leading)
                .background { ThemeSurface(theme: theme) }
                .overlay(alignment: .bottom) { rowProgress(item, color: color) }.clipShape(ThemePanelShape(theme: theme))
        }
    }

    private func percent(_ item: Upgrade, color: Color) -> some View {
        let outlined = theme == .mono || renderingMode != .fullColor
        return Text(item.progressText(at: date))
            .font(.system(size: 8.5, weight: .bold, design: theme.fontDesign)).monospacedDigit()
            .foregroundStyle(outlined ? theme.foreground : Color.black.opacity(0.8)).padding(.horizontal, 4.5).padding(.vertical, 1.5)
            .background {
                ThemePanelShape(theme: theme, cornerRadius: theme == .elixir || theme == .glass ? 12 : 2)
                    .fill(outlined ? Color.clear : color)
                    .overlay { ThemePanelShape(theme: theme, cornerRadius: 2).stroke(outlined ? theme.foreground.opacity(0.4) : .clear, lineWidth: 0.7) }
            }.fixedSize()
    }

    private func rowProgress(_ item: Upgrade, color: Color) -> some View {
        ThemeProgressBar(theme: theme, progress: item.progress(at: date), color: color, style: style)
            .frame(height: style == .tubes || theme == .glass ? 3 : 2)
    }

    private func progressColor(_ item: Upgrade) -> Color {
        guard theme == .elixir else { return theme.color(for: item.category) }
        let progress = item.progress(at: date)
        return progress >= 0.8 ? Color(hex: 0x8ED879) : progress >= 0.5 ? Color(hex: 0xD2D458) : Color(hex: 0xF4BB59)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 7) {
            if items.isEmpty {
                Label("升级已完成", systemImage: "checkmark.circle").font(.system(size: 11)).foregroundStyle(theme.readyColor)
                cooldownRows
            } else {
                ForEach(Array(items.prefix(2))) { pair in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 3) {
                            Text(pair.upgrade.name + " → \(pair.upgrade.targetLevel)").font(.system(size: 10.5, weight: .semibold))
                                .lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                            percent(pair.upgrade, color: progressColor(pair.upgrade))
                        }
                        CountdownText(end: pair.upgrade.end, date: date, widget: !preview, widgetPreview: preview)
                            .font(.system(size: 9.5, weight: .medium)).foregroundStyle(theme.accent)
                        rowProgress(pair.upgrade, color: progressColor(pair.upgrade))
                    }
                }
            }
            Spacer(minLength: 0)
            Text("工人空闲 \(accounts.reduce(0) { $0 + $1.workSlots(for: .builder, at: date).free }) / \(accounts.reduce(0) { $0 + $1.workSlots(for: .builder, at: date).total })")
                .font(.system(size: 8)).foregroundStyle(theme.secondaryForeground).lineLimit(1)
        }.frame(maxHeight: .infinity, alignment: .top)
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 7) {
            Spacer(minLength: 0)
            Image(systemName: "square.and.arrow.down").foregroundStyle(theme.accent)
            Text("先导入你的村庄").font(.system(size: 12, weight: .semibold))
            Text("点击卡片打开应用").font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var cooldownRows: some View {
        if !cooldowns.isEmpty {
            if family == .systemSmall {
                VStack(spacing: 2) {
                    ForEach(cooldowns) { cooldown in
                        HStack(spacing: 4) {
                            Image(systemName: cooldown.kind.symbol).frame(width: 10)
                            Text(cooldown.kind.title).lineLimit(1).minimumScaleFactor(0.85)
                            Spacer(minLength: 1)
                            CountdownText(end: cooldown.effectiveReadyAt, finishedText: "已就绪", date: date, widget: !preview, showsDays: false, widgetPreview: preview)
                        }.font(.system(size: 8, weight: .medium))
                            .foregroundStyle(cooldown.effectiveReadyAt > date ? theme.accent : theme.readyColor)
                    }
                }
            } else {
                HStack(spacing: 5) {
                    ForEach(cooldowns) { cooldown in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 3) {
                                Image(systemName: cooldown.kind.symbol).font(.system(size: 8))
                                Text(cooldown.availableAt > date ? cooldown.kind.title + " · 升级中" : cooldown.kind.title)
                                    .font(.system(size: 8.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.85)
                            }
                            CountdownText(end: cooldown.effectiveReadyAt, finishedText: "已就绪", date: date, widget: !preview, showsDays: false, widgetPreview: preview)
                                .font(.system(size: 8, weight: .medium))
                        }
                        .foregroundStyle(cooldown.effectiveReadyAt > date ? theme.rowForeground : theme.readyColor)
                        .padding(.horizontal, 5.5).padding(.vertical, 4)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .background { ThemeSurface(theme: theme) }
                    }
                }.frame(height: 30)
            }
        }
    }

    @ViewBuilder private var warRow: some View {
        if let war {
            HStack(spacing: 4) {
                Image(systemName: "shield.lefthalf.filled")
                Text("\(war.title) · ★ \(war.oursStars)–\(war.theirsStars)").lineLimit(1)
                Spacer(minLength: 0)
                CountdownText(end: war.end, date: date, widget: !preview, widgetPreview: preview)
            }.font(.system(size: 8, weight: .medium)).foregroundStyle(theme.accent).frame(height: 14)
        }
    }

    private func cooldownTitle(_ cooldown: Cooldown) -> String {
        if cooldown.availableAt > date { return cooldown.kind.title + " · 升级中" }
        let category: UpgradeCategory = cooldown.kind == .assistant ? .lab : .builder
        if cooldown.kind != .clockTower, let assigned = singleAccount?.active(at: date).first(where: { $0.category == category && $0.helperEnd.map { $0 > date } == true }) {
            return cooldown.kind.title + " · " + assigned.name
        }
        return cooldown.kind.title
    }
}

private struct WidgetBoostLabel {
    let boost: ActiveBoost
    let accountName: String?
    let countdownWidth: CGFloat
    let width: CGFloat
}

private struct WidgetSectionHeaderLayout {
    let boosts: [WidgetBoostLabel]
    let rows: [[Int]]
    let slots: String?
    let width: CGFloat
    var extraHeight: Double { Double(rows.count - 1) * 11.5 }
}

enum PreviewData {
    static func database(now: Date = Date()) -> Database {
        var account = Account(tag: "#DEMO0001", name: "示例村庄 · TH19", townHall: 19, huts: 6,
                              lastExport: now.addingTimeInterval(-2340), updated: now, upgrades: [])
        let definitions: [(Int, Int, UpgradeCategory, Double)] = [
            (1000106, 2, .builder, 131152), (1000108, 0, .builder, 362295),
            (1000107, 0, .builder, 398008), (1000027, 11, .builder, 495431),
            (1000108, 0, .builder, 505077), (1000107, 0, .builder, 608871),
            (4000053, 8, .lab, 185029), (73000009, 11, .pets, 1551),
            (28000005, 31, .bb, 140529), (1000046, 8, .bb, 195000),
            (4000031, 18, .starlab, 200000), (1000018, 20, .builder, 715000)
        ]
        let progress = [0.62, 0.63, 0.60, 0.30, 0.45, 0.39, 0.81, 0.99, 0.69, 0.40, 0.25, 0.55]
        account.upgrades = definitions.enumerated().map { index, row in
            Upgrade(id: "preview\(index)", dataID: row.0, level: row.1, targetLevel: row.1 + 1,
                    source: "preview", category: row.2, rawSeconds: row.3,
                    end: now.addingTimeInterval(row.3), duration: row.3 / (1 - progress[index]), durationEstimated: false)
        }
        account.boosts = [Boost(kind: .researchPotion, start: now.addingTimeInterval(-1200), end: now.addingTimeInterval(15720)),
                          Boost(kind: .petPotion, start: now.addingTimeInterval(-600), end: now.addingTimeInterval(12120))]
        account.clockTower = ClockTower(level: 8, cooldownEnd: now.addingTimeInterval(3600))
        account.helpers = ["apprentice": Helper(level: 8), "assistant": Helper(level: 4, cooldownEnd: now.addingTimeInterval(46200))]
        var database = Database()
        database.accounts[account.tag] = account
        database.settings.widgetAccountTag = account.tag
        return database
    }
}
