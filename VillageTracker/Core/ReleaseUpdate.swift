import Foundation

struct ReleaseVersion: Comparable, Equatable, Sendable {
    let major: Int
    let minor: Int
    let patch: Int

    init?(_ value: String) {
        let text = value.hasPrefix("v") ? String(value.dropFirst()) : value
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy({ $0.isASCII && $0.isNumber }) }),
              let major = Int(parts[0]), let minor = Int(parts[1]), let patch = Int(parts[2]),
              [major, minor, patch].allSatisfy({ $0 <= 999_999 }) else { return nil }
        self.major = major; self.minor = minor; self.patch = patch
    }
    var text: String { "\(major).\(minor).\(patch)" }
    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

struct ReleaseUpdateClient: Sendable {
    static let repository = "sssoraxy/coc-notification"
    static let latestPage = URL(string: "https://github.com/\(repository)/releases/latest")!
    static let endpoints = [
        URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!,
        URL(string: "https://testingcf.jsdelivr.net/gh/\(repository)@release-info/latest.json")!,
        URL(string: "https://gcore.jsdelivr.net/gh/\(repository)@release-info/latest.json")!
    ]
    var http = HTTPSClient.live

    static func decode(_ data: Data, github: Bool) -> ReleaseVersion? {
        guard data.count <= 256_000,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if github {
            guard object["draft"] as? Bool == false, object["prerelease"] as? Bool == false,
                  let tag = object["tag_name"] as? String, let version = ReleaseVersion(tag),
                  object["html_url"] as? String == "https://github.com/\(repository)/releases/tag/\(tag)" else { return nil }
            return version
        }
        guard object["schema"] as? Int == 1, object["repository"] as? String == repository,
              let value = object["version"] as? String, let version = ReleaseVersion(value),
              object["tag"] as? String == "v" + version.text else { return nil }
        return version
    }

    func latest(endpoints: [URL] = Self.endpoints) async throws -> ReleaseVersion {
        let best = await withTaskGroup(of: ReleaseVersion?.self) { group in
            for url in endpoints {
                group.addTask {
                    do {
                        let response = try await http.get(url, timeout: 8)
                        guard response.status == 200 else { return nil }
                        return Self.decode(response.data, github: url.host == "api.github.com")
                    } catch { return nil }
                }
            }
            var newest: ReleaseVersion?
            // A fast but stale CDN response must not hide a newer GitHub release.
            for await candidate in group {
                if let candidate, newest == nil || candidate > newest! { newest = candidate }
            }
            return newest
        }
        try Task.checkCancellation()
        guard let best else { throw URLError(.cannotConnectToHost) }
        return best
    }
}
