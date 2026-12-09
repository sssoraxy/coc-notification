import Foundation
import UIKit

@MainActor
enum ResourceService {
    static func refresh(force: Bool = false, forceIconKeys: Set<String> = [], skipRemoteStaticData: Bool = false) async {
        guard !Task.isCancelled else { return }
        guard let database = try? SharedStore.load(), let base = try? SharedStore.directory() else { return }
        let directory = base.appendingPathComponent("icons")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var seen = Set<String>()
        let items = database.orderedAccounts.flatMap { $0.active(at: Date()) }.filter { seen.insert(AssetCache.key($0)).inserted }
        await withTaskGroup(of: Void.self) { group in
            for batch in stride(from: 0, to: min(items.count, 60), by: 4) {
                for item in items[batch..<min(batch + 4, min(items.count, 60))] {
                    let forceItem = force || forceIconKeys.contains(AssetCache.key(item))
                    group.addTask { await download(item, directory: directory, force: forceItem) }
                }
                await group.waitForAll()
                if Task.isCancelled { break }
            }
        }
        guard !Task.isCancelled else { return }
        await refreshDurations(base: base, force: force, skipRemoteStaticData: skipRemoteStaticData)
    }
    private static func download(_ item: Upgrade, directory: URL, force: Bool) async {
        let file = directory.appendingPathComponent("\(AssetCache.key(item)).png")
        guard force || !FileManager.default.fileExists(atPath: file.path) else { return }
        let failure = directory.appendingPathComponent("\(AssetCache.key(item)).failed")
        if !force, let attributes = try? FileManager.default.attributesOfItem(atPath: failure.path),
           let date = attributes[.modificationDate] as? Date, Date().timeIntervalSince(date) < 86400 { return }
        for url in AssetCache.candidates(item) {
            if Task.isCancelled { return }
            do {
                let data: Data
                #if DEBUG && targetEnvironment(simulator)
                if url.isFileURL {
                    data = try Data(contentsOf: url)
                } else {
                    let request = URLRequest(url: url, cachePolicy: force ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy, timeoutInterval: 5)
                    let (fetched, response) = try await URLSession.shared.data(for: request)
                    try Task.checkCancellation()
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
                    data = fetched
                }
                #else
                guard url.scheme?.lowercased() == "https" else { continue }
                let request = URLRequest(url: url, cachePolicy: force ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy, timeoutInterval: 5)
                let (fetched, response) = try await URLSession.shared.data(for: request)
                try Task.checkCancellation()
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { continue }
                data = fetched
                #endif
                guard data.count < 5_000_000,
                      let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { continue }
                let renderer = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 80))
                let png = renderer.pngData { _ in
                    let scale = min(80 / image.size.width, 80 / image.size.height)
                    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                    image.draw(in: CGRect(x: (80 - size.width) / 2, y: (80 - size.height) / 2, width: size.width, height: size.height))
                }
                try png.write(to: file, options: .atomic)
                try? FileManager.default.removeItem(at: failure)
                AssetCache.invalidate(item)
                return
            } catch {
                if TaskCancellation.isCancellation(error) || Task.isCancelled { return }
            }
        }
        guard !Task.isCancelled else { return }
        try? Data().write(to: failure)
    }
    private static func refreshDurations(base: URL, force: Bool, skipRemoteStaticData: Bool = false) async {
        let file = base.appendingPathComponent("durations.json")
        var durations: [String: [String: Double]] = [:]
        if let data = try? Data(contentsOf: file), let cached = try? JSONDecoder().decode([String: [String: Double]].self, from: data) { durations = cached }
        let modified = (try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate]) as? Date ?? .distantPast
        if !skipRemoteStaticData && (force || Date().timeIntervalSince(modified) > 7 * 86400) {
            for endpoint in ["https://assets.clashk.ing/static_data.json", "https://assets.clashk.ing/static_data"] {
                guard !Task.isCancelled else { return }
                do {
                    let request = URLRequest(url: URL(string: endpoint)!, cachePolicy: force ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy, timeoutInterval: 8)
                    let (data, response) = try await URLSession.shared.data(for: request)
                    try Task.checkCancellation()
                    guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 30_000_000 else { continue }
                    let object = try JSONSerialization.jsonObject(with: data)
                    var found: [String: [String: Double]] = [:]
                    UpgradeDurations.collect(object, into: &found)
                    if !found.isEmpty { durations = found; try JSONEncoder().encode(found).write(to: file, options: .atomic); break }
                } catch {
                    if TaskCancellation.isCancellation(error) || Task.isCancelled { return }
                }
            }
        }
        let effective = UpgradeDurations.merge(base: durations, override: GameDataOverrides.current.durations)
        guard !effective.isEmpty else { return }
        let partialPatchOnly = durations.isEmpty
        try? SharedStore.update { database in
            for tag in Array(database.accounts.keys) {
                guard var account = database.accounts[tag] else { continue }
                UpgradeDurations.apply(effective, to: &account, preserveUnlisted: partialPatchOnly)
                database.accounts[tag] = account
            }
        }
    }
}
