import AppKit
import SwiftUI

@main
struct AppPreviewGalleryRenderer {
    @MainActor static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw PreviewError.message("Provide the preview image directory.") }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        _ = NSApplication.shared
        let themes = [("elixir", "圣水之夜"), ("clash", "部落经典"), ("royal", "皇家金"),
                      ("glass", "液态玻璃"), ("mono", "极简单色"), ("graphite", "石墨")]
        let gallery = VStack(alignment: .leading, spacing: 20) {
            heading("App · 六种主题", subtitle: "模拟器实际界面 · 冷却单行 · 就绪配色随主题变化")
            ForEach(0..<2, id: \.self) { rowIndex in
                HStack(alignment: .top, spacing: 18) {
                    ForEach((rowIndex * 3)..<(rowIndex * 3 + 3), id: \.self) { themeIndex in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(themes[themeIndex].1).font(.system(size: 15, weight: .semibold))
                            screenshot(directory.appendingPathComponent("theme-app-\(themes[themeIndex].0).png"), width: 218)
                        }
                    }
                }
            }
        }.padding(24).background(Color(red: 0.94, green: 0.95, blue: 0.97))
            .foregroundStyle(Color(red: 0.08, green: 0.1, blue: 0.13)).environment(\.colorScheme, .light)
        try save(gallery, to: directory.appendingPathComponent("theme-app-gallery.png"))
        let settings = VStack(alignment: .leading, spacing: 20) {
            heading("冷却与免打扰", subtitle: "助手冷却提醒与每日免打扰时段")
            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("小时、分、秒 · 单行显示").font(.system(size: 15, weight: .semibold))
                    screenshot(directory.appendingPathComponent("app-cooldowns.png"), width: 300)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("每日自定义时段 · 支持跨午夜").font(.system(size: 15, weight: .semibold))
                    screenshot(directory.appendingPathComponent("app-quiet-hours.png"), width: 300)
                }
            }
        }.padding(24).background(Color(red: 0.94, green: 0.95, blue: 0.97))
            .foregroundStyle(Color(red: 0.08, green: 0.1, blue: 0.13)).environment(\.colorScheme, .light)
        try save(settings, to: directory.appendingPathComponent("settings-gallery.png"))
    }

    private static func heading(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 24, weight: .bold))
            Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private static func screenshot(_ url: URL, width: CGFloat) -> some View {
        Group {
            if let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFit().frame(width: width)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                Text("截图缺失：\(url.lastPathComponent)")
            }
        }
    }

    @MainActor private static func save<Content: View>(_ view: Content, to url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw PreviewError.message("Unable to render \(url.lastPathComponent)")
        }
        try data.write(to: url)
    }
}

private enum PreviewError: Error {
    case message(String)
}
