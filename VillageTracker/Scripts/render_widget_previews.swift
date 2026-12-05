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
                .background(AppTheme.elixir.gradient, in: RoundedRectangle(cornerRadius: 24))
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
            .background(AppTheme.elixir.gradient, in: RoundedRectangle(cornerRadius: 24))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .environment(\.colorScheme, .dark)
        let boostRenderer = ImageRenderer(content: boostPanel)
        boostRenderer.scale = 2
        if let image = boostRenderer.cgImage,
           let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try data.write(to: output.appendingPathComponent("widget-large-boosts.png"))
            print("large-boosts: 338 × 354")
        }
    }
}
