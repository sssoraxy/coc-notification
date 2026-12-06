import Foundation

struct HTTPPayload: Sendable {
    var data: Data
    var status: Int
}

struct HTTPSClient: Sendable {
    var load: @Sendable (URLRequest) async throws -> HTTPPayload

    static let live = HTTPSClient { request in
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return HTTPPayload(data: data, status: response.statusCode)
    }

    func get(_ url: URL, token: String? = nil, timeout: TimeInterval = 10) async throws -> HTTPPayload {
        guard url.scheme == "https" else { throw URLError(.unsupportedURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("VillageTracker", forHTTPHeaderField: "User-Agent")
        // The optional game API key is never sent to an update CDN or public API.
        if let token, url.host == "cocproxy.royaleapi.dev" {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        return try await load(request)
    }
}
