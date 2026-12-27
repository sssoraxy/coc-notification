import Foundation

struct GameDataPatch: Codable, Equatable, Sendable {
    static let supportedSchema = 1
    static let repository = ReleaseUpdateClient.repository
    static let branch = "release-info"

    var schema: Int = supportedSchema
    var version: Int = 0
    var summary: String = ""
    var updatedAt: String?
    var namesZh: [String: String] = [:]
    var namesEn: [String: String] = [:]
    var durations: UpgradeDurations.Table = [:]
    var icons: [String: String] = [:]

    enum CodingKeys: String, CodingKey {
        case schema, version, summary, durations, icons
        case updatedAt = "updated_at"
        case namesZh = "names_zh"
        case namesEn = "names_en"
    }

    init(
        schema: Int = supportedSchema,
        version: Int = 0,
        summary: String = "",
        updatedAt: String? = nil,
        namesZh: [String: String] = [:],
        namesEn: [String: String] = [:],
        durations: UpgradeDurations.Table = [:],
        icons: [String: String] = [:]
    ) {
        self.schema = schema
        self.version = version
        self.summary = summary
        self.updatedAt = updatedAt
        self.namesZh = namesZh
        self.namesEn = namesEn
        self.durations = durations
        self.icons = icons
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schema = try c.decode(Int.self, forKey: .schema)
        version = try c.decode(Int.self, forKey: .version)
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        updatedAt = try c.decodeIfPresent(String.self, forKey: .updatedAt)
        namesZh = try c.decodeIfPresent([String: String].self, forKey: .namesZh) ?? [:]
        namesEn = try c.decodeIfPresent([String: String].self, forKey: .namesEn) ?? [:]
        durations = try c.decodeIfPresent(UpgradeDurations.Table.self, forKey: .durations) ?? [:]
        icons = try c.decodeIfPresent([String: String].self, forKey: .icons) ?? [:]
    }

    static var embedded: GameDataPatch? {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "game-data", withExtension: "json", subdirectory: "GameData"),
              let data = try? Data(contentsOf: url) else { return nil }
        return GameDataPatchClient.decode(data)
    }

    static func installed(stored: GameDataPatch?, embedded: GameDataPatch?) -> GameDataPatch? {
        switch (stored, embedded) {
        case let (.some(stored), .some(embedded)):
            return stored.version >= embedded.version ? stored : embedded
        case let (.some(stored), .none):
            return stored
        case let (.none, .some(embedded)):
            return embedded
        case (.none, .none):
            return nil
        }
    }

    var isValid: Bool {
        schema == Self.supportedSchema && version > 0
    }

    func iconURLs(for key: String) -> [URL] {
        guard let raw = icons[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return []
        }
        if raw.hasPrefix("https://") || raw.hasPrefix("file://") {
            return URL(string: raw).map { [$0] } ?? []
        }
        let clean = raw.hasPrefix("/") ? String(raw.dropFirst()) : raw
        guard !clean.contains(".."), !clean.contains("://") else { return [] }
        return [
            URL(string: "https://testingcf.jsdelivr.net/gh/\(Self.repository)@\(Self.branch)/\(clean)"),
            URL(string: "https://gcore.jsdelivr.net/gh/\(Self.repository)@\(Self.branch)/\(clean)"),
            URL(string: "https://raw.githubusercontent.com/\(Self.repository)/\(Self.branch)/\(clean)")
        ].compactMap { $0 }
    }
}

enum GameDataOverrides {
    private static let lock = NSLock()
    private static var active = GameDataPatch()

    static var current: GameDataPatch {
        lock.lock()
        defer { lock.unlock() }
        return active
    }

    static func set(_ patch: GameDataPatch) {
        lock.lock()
        active = patch
        lock.unlock()
    }

    static func reset() {
        set(GameDataPatch())
    }
}

struct GameDataPatchClient: Sendable {
    static let endpoints = [
        URL(string: "https://testingcf.jsdelivr.net/gh/\(GameDataPatch.repository)@\(GameDataPatch.branch)/game-data.json")!,
        URL(string: "https://gcore.jsdelivr.net/gh/\(GameDataPatch.repository)@\(GameDataPatch.branch)/game-data.json")!,
        URL(string: "https://raw.githubusercontent.com/\(GameDataPatch.repository)/\(GameDataPatch.branch)/game-data.json")!
    ]
    var http = HTTPSClient.live

    static func decode(_ data: Data) -> GameDataPatch? {
        guard data.count <= 1_000_000,
              let patch = try? JSONDecoder().decode(GameDataPatch.self, from: data),
              patch.isValid else { return nil }
        return patch
    }

    func latest(endpoints: [URL] = Self.endpoints) async throws -> GameDataPatch {
        let best = await withTaskGroup(of: GameDataPatch?.self) { group in
            for url in endpoints {
                group.addTask {
                    do {
                        let response = try await http.get(url, timeout: 8)
                        guard response.status == 200 else { return nil }
                        return Self.decode(response.data)
                    } catch { return nil }
                }
            }
            var newest: GameDataPatch?
            for await candidate in group {
                if let candidate, newest == nil || candidate.version > newest!.version {
                    newest = candidate
                }
            }
            return newest
        }
        try Task.checkCancellation()
        guard let best else { throw URLError(.cannotConnectToHost) }
        return best
    }
}
