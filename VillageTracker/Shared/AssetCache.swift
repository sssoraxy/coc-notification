import Foundation
import UIKit

enum AssetCache {
    static func key(_ item: Upgrade) -> String {
        [4, 26, 28, 73].contains(item.dataID / 1_000_000) ? "\(item.dataID)" : "\(item.dataID)_\(item.targetLevel)"
    }
    static func image(_ item: Upgrade) -> UIImage? {
        guard let directory = try? SharedStore.directory() else { return nil }
        return UIImage(contentsOfFile: directory.appendingPathComponent("icons/\(key(item)).png").path)
    }
    static func candidates(_ item: Upgrade) -> [URL] {
        guard let name = ItemNames.english[item.dataID] else { return [] }
        let slug = name.lowercased().replacingOccurrences(of: " ", with: "_").filter { !".?'’".contains($0) }
        let village = [.bb, .starlab].contains(item.category) ? "builder-base" : "home-village"
        let group = item.dataID / 1_000_000
        var paths: [String] = []
        switch group {
        case 1, 12:
            let section = group == 1 ? "buildings" : "traps"
            paths = ["\(section)/\(village)/\(slug)/level_\(item.targetLevel).webp", "\(section)/\(village)/\(slug)/level_\(max(1, item.level)).webp", "\(section)/\(village)/\(slug)/icon.webp"]
        case 4: paths = ["troops/\(slug)/icon.webp", "troops/\(slug).webp"]
        case 26: paths = ["spells/\(slug).webp", "spells/\(slug.replacingOccurrences(of: "_spell", with: "")).webp", "spells/\(slug)/icon.webp"]
        case 28: paths = ["heroes/\(slug)/icon.webp", "heroes/\(slug).webp"]
        case 73: paths = ["pets/\(slug)/icon.webp", "pets/\(slug).webp"]
        default: paths = ["guardians/\(slug)/icon.webp", "guardians/\(slug)/level_\(item.targetLevel).webp", "guardians/\(slug).webp"]
        }
        return paths.compactMap { URL(string: "https://assets.clashk.ing/" + $0) }
    }
}
