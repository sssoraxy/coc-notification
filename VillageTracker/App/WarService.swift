import Foundation

@MainActor
final class WarService {
    static let shared = WarService()
    private var proxyUnavailableUntil = Date.distantPast
    private struct APIError: LocalizedError {
        var code: Int
        var reason: String
        var errorDescription: String? { "\(code)：\(reason)" }
    }
    private func get(_ path: String) async throws -> [String: Any] {
        let key = APIKeyStore.read()
        var sources: [(String, String?)] = []
        if !key.isEmpty { sources.append(("https://cocproxy.royaleapi.dev/v1/", key)) }
        if Date() > proxyUnavailableUntil { sources.append(("https://proxy.clashk.ing/v1/", nil)) }
        var last: Error = TrackerError.message("免费代理暂时不可用，请稍后重试或填写备用 API 密钥。")
        for (base, token) in sources {
            guard let url = URL(string: base + path) else { continue }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
                guard code == 200, !json.isEmpty, json["reason"] == nil else {
                    let reason = json["reason"] as? String ?? "服务返回异常"
                    throw APIError(code: code, reason: reason == "accessDenied.invalidIp" ? "备用 API 密钥的 IP 白名单与代理不匹配" : reason)
                }
                return json
            } catch {
                last = error
                if let api = error as? APIError {
                    if api.code == 404 || api.reason == "accessDenied" { throw api }
                } else if token == nil { proxyUnavailableUntil = Date().addingTimeInterval(1800) }
            }
        }
        throw last
    }
    private func encoded(_ tag: String) -> String {
        tag.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? tag
    }
    private func date(_ value: Any?) -> Date? {
        guard let value = value as? String else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(secondsFromGMT: 0)
        format.dateFormat = "yyyyMMdd'T'HHmmss.SSS'Z'"
        if let date = format.date(from: value) { return date }
        format.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return format.date(from: value)
    }
    private func summarize(_ json: [String: Any], clanTag: String, league: Bool) -> War? {
        guard let clan = json["clan"] as? [String: Any], let opponent = json["opponent"] as? [String: Any],
              let start = date(json["startTime"]), let end = date(json["endTime"]) else { return nil }
        let ours = clan["tag"] as? String == clanTag ? clan : opponent
        let theirs = clan["tag"] as? String == clanTag ? opponent : clan
        guard ours["tag"] as? String == clanTag else { return nil }
        var type = league ? "cwl" : "war"
        if !league, let prep = date(json["preparationStartTime"]),
           [5, 15, 30, 60, 120, 240, 360, 480, 720, 960, 1200, 1440].contains(where: { abs(start.timeIntervalSince(prep) / 60 - Double($0)) < 1 }) { type = "friendly" }
        var members: [String: Int] = [:]
        for member in ours["members"] as? [[String: Any]] ?? [] {
            if let tag = member["tag"] as? String { members[tag] = (member["attacks"] as? [Any])?.count ?? 0 }
        }
        return War(clanTag: clanTag, type: type, state: json["state"] as? String ?? "", start: start, end: end,
            ours: ours["name"] as? String ?? "我方", theirs: theirs["name"] as? String ?? "对方",
            oursStars: ExportParser.int(ours["stars"]), theirsStars: ExportParser.int(theirs["stars"]),
            attacksPerMember: max(1, ExportParser.int(json["attacksPerMember"])), members: members)
    }
    private func fetchWar(_ tag: String) async throws -> WarCache {
        var note = ""
        do {
            let current = try await get("clans/\(encoded(tag))/currentwar")
            if ["inWar", "preparation"].contains(current["state"] as? String ?? ""), let war = summarize(current, clanTag: tag, league: false) {
                return WarCache(fetched: Date(), war: war, note: "")
            }
        } catch {
            if let api = error as? APIError, api.code == 403 { note = "普通部落战记录未公开。" }
            else { throw error }
        }
        let group: [String: Any]
        do { group = try await get("clans/\(encoded(tag))/currentwar/leaguegroup") }
        catch {
            if let api = error as? APIError, api.code == 404 { return WarCache(fetched: Date(), note: note + "暂无进行中的战争") }
            throw error
        }
        var preparation: War?
        var calls = 0
        for round in (group["rounds"] as? [[String: Any]] ?? []).reversed() {
            for warTag in (round["warTags"] as? [String] ?? []).filter({ $0 != "#0" }) {
                guard calls < 20 else { break }
                calls += 1
                let json = try await get("clanwarleagues/wars/\(encoded(warTag))")
                guard let war = summarize(json, clanTag: tag, league: true) else { continue }
                if war.state == "inWar" { return WarCache(fetched: Date(), war: war, note: "") }
                if war.state == "preparation", preparation == nil { preparation = war }
                break
            }
            if calls >= 20 { break }
        }
        return WarCache(fetched: Date(), war: preparation, note: preparation == nil ? note + "暂无进行中的战争" : "")
    }
    func refresh(force: Bool = false) async throws {
        let snapshot = try SharedStore.load()
        var checked = Set<String>()
        for account in snapshot.orderedAccounts {
            try Task.checkCancellation()
            var clan = account.clan
            if force || account.clanChecked == nil || Date().timeIntervalSince(account.clanChecked!) > 21600 {
                do {
                    let player = try await get("players/\(encoded(account.tag))")
                    let info = player["clan"] as? [String: Any]
                    clan = (info?["tag"] as? String).map { Clan(tag: $0, name: info?["name"] as? String ?? $0) }
                    try SharedStore.update { database in
                        guard database.accounts[account.tag] != nil else { return }
                        database.accounts[account.tag]?.clan = clan
                        database.accounts[account.tag]?.gameName = player["name"] as? String
                        database.accounts[account.tag]?.clanChecked = Date()
                        database.accounts[account.tag]?.networkError = nil
                    }
                } catch {
                    try SharedStore.update { $0.accounts[account.tag]?.networkError = error.localizedDescription }
                }
            }
            guard let clan, checked.insert(clan.tag).inserted else { continue }
            if !force, let cache = snapshot.wars[clan.tag], Date().timeIntervalSince(cache.fetched) < 600 { continue }
            do {
                let cache = try await fetchWar(clan.tag)
                try SharedStore.update { $0.wars[clan.tag] = cache }
            } catch {
                // A network outage does not discard the last known war or its reminders.
                try SharedStore.update { database in
                    if database.wars[clan.tag] != nil { database.wars[clan.tag]?.note = "更新失败：\(error.localizedDescription)" }
                    else { database.wars[clan.tag] = WarCache(fetched: .distantPast, note: error.localizedDescription) }
                }
            }
        }
    }
}
