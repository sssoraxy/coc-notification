// Render the actual shared SwiftUI panel on macOS, without an iOS Simulator.
import AppKit
import SwiftUI
import WidgetKit

enum AssetCache {
    static func image(_ item: Upgrade) -> NSImage? { nil }
}

@main
struct WidgetPreviewRenderer {
    @MainActor static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        _ = NSApplication.shared
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let database = PreviewData.database(now: date)
        for (name, family, width, height, style) in [
            ("small", WidgetFamily.systemSmall, 170.0, 170.0, ProgressStyle.bars),
            ("medium", .systemMedium, 344.0, 170.0, .bars),
            ("large", .systemLarge, 344.0, 360.0, .bars),
            ("large-tall", .systemLarge, 364.0, 392.0, .bars),
            ("large-grid", .systemLarge, 344.0, 360.0, .grid)
        ] {
            let panel = WidgetPanel(database: database, accountTag: database.settings.widgetAccountTag, date: date,
                                    family: family, theme: .elixir, style: style, preview: true)
                .frame(width: width, height: height)
                .background { ThemeBackground(theme: .elixir) }
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: panel)
            renderer.scale = 2
            guard let image = renderer.cgImage else { throw TrackerError.message("Unable to render \(name)") }
            let bitmap = NSBitmapImageRep(cgImage: image)
            guard let data = bitmap.representation(using: .png, properties: [:]) else { throw TrackerError.message("Unable to encode preview") }
            try data.write(to: output.appendingPathComponent("widget-\(name).png"))
            print("\(name): \(Int(width)) × \(Int(height))")
        }

        var boostedDB = PreviewData.database(now: date)
        if let tag = boostedDB.settings.widgetAccountTag, var account = boostedDB.accounts[tag] {
            account.boosts = [
                Boost(kind: .builderPotion, start: date.addingTimeInterval(-600), end: date.addingTimeInterval(3000)),
                Boost(kind: .builderBite, start: date.addingTimeInterval(-600), end: date.addingTimeInterval(3000)),
                Boost(kind: .researchPotion, start: date.addingTimeInterval(-1200), end: date.addingTimeInterval(15720)),
                Boost(kind: .studySoup, start: date.addingTimeInterval(-600), end: date.addingTimeInterval(3000)),
                Boost(kind: .petPotion, start: date.addingTimeInterval(-600), end: date.addingTimeInterval(12120))
            ]
            account.clockTower = ClockTower(level: 10, cooldownEnd: date.addingTimeInterval(78000), boostEnd: date.addingTimeInterval(1520))
            if !account.upgrades.isEmpty { account.upgrades[0].helperEnd = date.addingTimeInterval(1800) }
            account.helpers = [
                "apprentice": Helper(level: 8, cooldownEnd: date.addingTimeInterval(79200)),
                "assistant": Helper(level: 4, cooldownEnd: date.addingTimeInterval(46200))
            ]
            boostedDB.accounts[tag] = account
        }
        let boostPanel = WidgetPanel(database: boostedDB, accountTag: boostedDB.settings.widgetAccountTag, date: date,
                                     family: .systemLarge, theme: .elixir, style: .bars, preview: true)
            .frame(width: 338, height: 354)
            .background { ThemeBackground(theme: .elixir) }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .environment(\.colorScheme, .dark)
        let boostRenderer = ImageRenderer(content: boostPanel)
        boostRenderer.scale = 2
        if let image = boostRenderer.cgImage,
           let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try data.write(to: output.appendingPathComponent("widget-large-boosts.png"))
            print("large-boosts: 338 × 354")
        }

        var nightDB = database
        if let tag = nightDB.settings.widgetAccountTag {
            nightDB.accounts[tag]?.upgrades.removeAll { [.builder, .lab, .pets].contains($0.category) }
        }
        // Long localized names, two-digit levels and estimated progress compete
        // for the same horizontal space on the narrowest test card.
        var namesDB = Database()
        let sample = try ExportParser.parse("""
        {"tag":"#DEMO0157","timestamp":\(Int(date.timeIntervalSince1970) - 12600),
         "buildings":[{"data":1000001,"lvl":19},{"data":1000015,"cnt":5},{"data":1000021,"lvl":10,"timer":186000}],
         "guardians":[{"data":107000008,"lvl":1,"timer":59000}],
         "spells":[{"data":26000009,"lvl":8,"timer":126000},{"data":26000070,"lvl":3,"timer":196000,"goblin":1}],
         "units":[{"data":4000195,"lvl":10,"timer":229000}],
         "buildings2":[{"data":1000065,"lvl":3,"timer":126500}],
         "units2":[{"data":4000031,"lvl":17,"timer":133500}],
         "boosts":{"clocktower_cooldown":18400},
         "helpers":[{"data":124000000,"lvl":5,"helper_cooldown":28000},{"data":124000001,"lvl":6,"helper_cooldown":28000}]}
        """, now: date)
        ExportParser.merge(sample, into: &namesDB)
        namesDB.settings.widgetAccountTag = sample.tag
        var reimportDB = database
        if let tag = reimportDB.settings.widgetAccountTag, var account = reimportDB.accounts[tag] {
            // A fresh Home Village upgrade can finish much later than every night upgrade.
            for index in account.upgrades.indices where account.upgrades[index].category == .builder {
                account.upgrades[index].end = date.addingTimeInterval(7 * 86400 + Double(index * 3600))
            }
            account.lastExport = date
            reimportDB.accounts[tag] = account
        }
        var allDB = boostedDB
        if var account = boostedDB.orderedAccounts.first {
            account.tag = "#DEMO0002"
            account.name = "第二座用于检查长名称换行的村庄"
            allDB.accounts[account.tag] = account
            allDB.settings.widgetAccountTag = nil
        }
        let scenarios: [(String, Database, Double, Double, ProgressStyle)] = [
            ("narrow", database, 300, 354, .bars),
            ("names-narrow", namesDB, 300, 354, .bars),
            ("boosts-narrow", boostedDB, 300, 354, .bars),
            ("boosts-wide", boostedDB, 390, 392, .bars),
            ("boosts-grid", boostedDB, 338, 354, .grid),
            ("all-accounts", allDB, 338, 354, .bars),
            ("night-only", nightDB, 338, 354, .bars),
            ("reimport", reimportDB, 338, 354, .bars)
        ]
        for (name, data, width, height, style) in scenarios {
            try save(panel(data, at: date, width: width, height: height, style: style),
                     to: output.appendingPathComponent("widget-\(name).png"))
        }
        let layoutGallery = HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("家乡完成后 · 建筑大师基地补位").font(.system(size: 14, weight: .semibold))
                panel(nightDB, at: date)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("导入新升级后 · 家乡优先").font(.system(size: 14, weight: .semibold))
                panel(reimportDB, at: date)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("多项加成 · 按宽度换行").font(.system(size: 14, weight: .semibold))
                panel(boostedDB, at: date)
            }
        }.padding(20).background(Color(hex: 0xF0F1F4)).foregroundStyle(Color(hex: 0x14181F))
        try save(layoutGallery, to: output.appendingPathComponent("widget-layout-gallery.png"))

        for theme in AppTheme.allCases {
            let panel = WidgetPanel(database: database, accountTag: database.settings.widgetAccountTag, date: date,
                                    family: .systemLarge, theme: theme, style: .bars, preview: true)
                .frame(width: 344, height: 360)
                .background { ThemeBackground(theme: theme) }
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .environment(\.colorScheme, .dark)
            try save(panel, to: output.appendingPathComponent("theme-\(theme.rawValue).png"))
        }
        let gallery = VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("COC小助手 · 六种主题").font(.system(size: 24, weight: .bold))
                Text("相同村庄数据 · 原生卡片真实渲染").font(.system(size: 13)).foregroundStyle(.secondary)
            }
            ForEach(0..<3, id: \.self) { rowIndex in
                HStack(alignment: .top, spacing: 20) {
                    ForEach(Array(AppTheme.allCases[(rowIndex * 2)..<(rowIndex * 2 + 2)])) { theme in
                        VStack(alignment: .leading, spacing: 7) {
                            Text(theme.title).font(.system(size: 17, weight: .semibold))
                            Text(theme.detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2).frame(height: 28, alignment: .topLeading)
                            WidgetPanel(database: database, accountTag: database.settings.widgetAccountTag, date: date,
                                        family: .systemLarge, theme: theme, style: .bars, preview: true)
                                .frame(width: 344, height: 360)
                                .background { ThemeBackground(theme: theme) }
                                .clipShape(RoundedRectangle(cornerRadius: 23))
                        }.frame(width: 344)
                    }
                }
            }
        }.padding(24).background(Color(hex: 0xF0F1F4)).foregroundStyle(Color(hex: 0x14181F))
            .environment(\.colorScheme, .light)
        try save(gallery, to: output.appendingPathComponent("theme-gallery.png"))
    }

    @MainActor private static func panel(_ database: Database, at date: Date, width: CGFloat = 338,
                                        height: CGFloat = 354, style: ProgressStyle = .bars) -> some View {
        WidgetPanel(database: database, accountTag: database.settings.widgetAccountTag, date: date,
                    family: .systemLarge, theme: .elixir, style: style, preview: true)
            .frame(width: width, height: height)
            .background { ThemeBackground(theme: .elixir) }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .environment(\.colorScheme, .dark)
    }

    @MainActor private static func save<Content: View>(_ view: Content, to url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw TrackerError.message("Unable to render \(url.lastPathComponent)")
        }
        try data.write(to: url)
    }
}
