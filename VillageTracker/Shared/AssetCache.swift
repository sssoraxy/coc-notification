import Foundation
import ImageIO
import UIKit

enum AssetCache {
    private static let icons: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 128
        cache.totalCostLimit = 4 * 1024 * 1024
        return cache
    }()

    static func image(_ item: Upgrade) -> UIImage? {
        let key = UpgradeIcons.key(item)
        if let cached = icons.object(forKey: key as NSString) { return cached }
        let stored = try? SharedStore.directory().appendingPathComponent("icons/\(key).png")
        let patch = Bundle.main.url(forResource: key, withExtension: "png", subdirectory: "GameData/icons")
        guard let image = stored.flatMap(load) ?? patch.flatMap(load)
            ?? UpgradeIcons.thumbnail(for: item).flatMap(UIImage.init(data:)) else {
            return nil
        }
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale) * 4
        icons.setObject(image, forKey: key as NSString, cost: cost)
        return image
    }

    private static func load(_ url: URL) -> UIImage? {
        guard Bundle.main.bundleURL.pathExtension == "appex" else { return UIImage(contentsOfFile: url.path) }
        // WidgetKit archives these 14 pt icons with each timeline.
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 40
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: thumbnail)
    }

    static func invalidate(_ item: Upgrade) { icons.removeObject(forKey: UpgradeIcons.key(item) as NSString) }
    static func removeCachedIcon(for key: String) {
        icons.removeObject(forKey: key as NSString)
        guard let directory = try? SharedStore.directory().appendingPathComponent("icons") else { return }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("\(key).png"))
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("\(key).failed"))
    }
    static func reset() { icons.removeAllObjects() }
}
