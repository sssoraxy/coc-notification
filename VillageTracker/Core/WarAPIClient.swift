import Foundation

enum WarAPIError: LocalizedError {
    case response(Int)
    case invalidData
    case playerNotIndexed
    case unavailable
    var errorDescription: String? {
        switch self {
        case .response(403): return "该部落对战记录未公开或备用密钥未获授权。"
        case .response(429): return "部落对战服务请求较多，请稍后再试。"
        case .response: return "部落对战数据服务暂时不可用，请稍后再试。"
        case .invalidData: return "部落对战服务返回的数据不完整，已保留原有记录。"
        case .playerNotIndexed: return "公开服务暂未收录此玩家，请稍后刷新；也可填写备用 API 密钥。"
        case .unavailable: return "暂时无法连接部落对战数据服务，请稍后刷新。"
        }
    }
}

struct WarPlayer {
    var name: String?
    var clan: Clan?
}

enum WarParser {
    static func date(_ value: Any?) -> Date? {
        guard let value = value as? String else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(secondsFromGMT: 0)
        for pattern in ["yyyyMMdd'T'HHmmss.SSS'Z'", "yyyyMMdd'T'HHmmss'Z'"] {
            format.dateFormat = pattern
            if let date = format.date(from: value) { return date }
        }
        return ISO8601DateFormatter().date(from: value)
    }

    static func summarize(_ json: [String: Any], clanTag: String, league: Bool) -> War? {
        guard let clan = json["clan"] as? [String: Any], let opponent = json["opponent"] as? [String: Any],
              let start = date(json["startTime"]), let end = date(json["endTime"]), end > start else { return nil }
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
        let attacks = ExportParser.int(json["attacksPerMember"])
        return War(clanTag: clanTag, type: type, state: json["state"] as? String ?? "", start: start, end: end,
                   ours: ours["name"] as? String ?? "我方", theirs: theirs["name"] as? String ?? "对方",
                   oursStars: ExportParser.int(ours["stars"]), theirsStars: ExportParser.int(theirs["stars"]),
                   attacksPerMember: attacks > 0 ? attacks : (league ? 1 : 2), members: members)
    }

    static func current(_ candidates: [War], now: Date) -> War? {
        candidates.filter { $0.end > now && ["inWar", "preparation"].contains($0.state) }
            .sorted {
                if ($0.start <= now) != ($1.start <= now) { return $0.start <= now }
                return $0.start < $1.start
            }.first.map { war in
                var war = war
                war.state = war.start > now ? "preparation" : "inWar"
                return war
            }
    }
}

struct WarAPIClient {
    var http = HTTPSClient.live
    private let publicBase = "https://api.clashk.ing/"
    private let keyedBase = "https://cocproxy.royaleapi.dev/v1/"
    private func encoded(_ tag: String) -> String { tag.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? tag }

    private func json(_ path: String, token: String? = nil) async throws -> Any {
        let url = URL(string: (token == nil ? publicBase : keyedBase) + path)!
        for attempt in 0..<2 {
            try Task.checkCancellation()
            do {
                let result = try await http.get(url, token: token, timeout: 8)
                try Task.checkCancellation()
                guard result.status == 200 else { throw WarAPIError.response(result.status) }
                guard result.data.count <= 8_000_000,
                      let object = try? JSONSerialization.jsonObject(with: result.data, options: [.fragmentsAllowed]) else { throw WarAPIError.invalidData }
                return object
            } catch {
                try TaskCancellation.check(error)
                if let failure = error as? WarAPIError {
                    switch failure {
                    case .response(let code) where code >= 500: break
                    default: throw error
                    }
                }
                if attempt == 1 { throw error }
                try await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        throw WarAPIError.unavailable
    }

    func player(_ tag: String, key: String = "") async throws -> WarPlayer {
        if !key.isEmpty {
            do {
                if let player = try await json("players/\(encoded(tag))", token: key) as? [String: Any], player["tag"] as? String == tag {
                    return Self.playerInfo(player)
                }
            } catch { try TaskCancellation.check(error) }
        }
        let result = try await json("v2/player/search?query=\(encoded(tag))&limit=10") as? [String: Any]
        guard let items = result?["items"] as? [[String: Any]] else { throw WarAPIError.invalidData }
        guard let player = items.first(where: { $0["tag"] as? String == tag }) else { throw WarAPIError.playerNotIndexed }
        return Self.playerInfo(player)
    }

    private static func playerInfo(_ object: [String: Any]) -> WarPlayer {
        let clan = object["clan"] as? [String: Any]
        return WarPlayer(name: object["name"] as? String,
                         clan: (clan?["tag"] as? String).map { Clan(tag: $0, name: clan?["name"] as? String ?? $0) })
    }

    func war(_ tag: String, key: String = "", now: Date = Date()) async throws -> WarCache {
        if !key.isEmpty {
            do { return try await keyedWar(tag, key: key, now: now) }
            catch { try TaskCancellation.check(error) }
        }
        var candidates: [War] = []
        var completeLookup = false
        var lastError: Error = WarAPIError.unavailable
        do {
            let basic = try await json("v2/war/\(encoded(tag))/basic")
            if let pointer = basic as? [String: Any], let endText = pointer["endTime"] as? String,
               let end = WarParser.date(endText), end > now {
                let detail = try await json("v2/war/\(encoded(tag))/previous/\(encoded(endText))")
                if let detail = detail as? [String: Any], let war = WarParser.summarize(detail, clanTag: tag, league: pointer["type"] as? String == "cwl") {
                    candidates.append(war)
                }
            }
        } catch { try TaskCancellation.check(error); lastError = error }
        if let war = WarParser.current(candidates, now: now) { return publicCache(war, now: now) }
        do {
            let group = try await json("v2/cwl/\(encoded(tag))/group") as? [String: Any]
            if let rounds = group?["rounds"] as? [[String: Any]] {
                completeLookup = true
                for round in rounds {
                    for object in round["warTags"] as? [Any] ?? [] {
                        if let detail = object as? [String: Any], let war = WarParser.summarize(detail, clanTag: tag, league: true) {
                            candidates.append(war)
                        }
                    }
                }
            }
        } catch { try TaskCancellation.check(error); lastError = error }
        if let war = WarParser.current(candidates, now: now) { return publicCache(war, now: now) }
        do {
            let history = try await json("v2/clan/\(encoded(tag))/wars?limit=10") as? [String: Any]
            guard let items = history?["items"] as? [[String: Any]] else { throw WarAPIError.invalidData }
            completeLookup = true
            for detail in items {
                let league = (detail["tag"] as? String).map { $0 != "#0" && !$0.isEmpty } ?? false
                if let war = WarParser.summarize(detail, clanTag: tag, league: league) { candidates.append(war) }
            }
        } catch { try TaskCancellation.check(error); lastError = error }
        if let war = WarParser.current(candidates, now: now) { return publicCache(war, now: now) }
        guard completeLookup else { throw lastError }
        return WarCache(fetched: now, note: "公开服务暂未收录进行中的部落对战，可能存在采集延迟。")
    }

    private func publicCache(_ war: War, now: Date) -> WarCache {
        WarCache(fetched: now, war: war, note: "ClashKing 公开记录，进攻与比分可能存在采集延迟。")
    }

    private func keyedWar(_ tag: String, key: String, now: Date) async throws -> WarCache {
        var currentDenied = false
        do {
            guard let current = try await json("clans/\(encoded(tag))/currentwar", token: key) as? [String: Any] else { throw WarAPIError.invalidData }
            if let war = WarParser.summarize(current, clanTag: tag, league: false), let active = WarParser.current([war], now: now) {
                return WarCache(fetched: now, war: active, note: "")
            }
        } catch WarAPIError.response(403) { currentDenied = true }
        var candidates: [War] = []
        do {
            guard let group = try await json("clans/\(encoded(tag))/currentwar/leaguegroup", token: key) as? [String: Any],
                  let rounds = group["rounds"] as? [[String: Any]] else { throw WarAPIError.invalidData }
            let tags = rounds.reversed().flatMap { $0["warTags"] as? [String] ?? [] }.filter { $0 != "#0" }.prefix(28)
            for warTag in tags {
                if let detail = try await json("clanwarleagues/wars/\(encoded(warTag))", token: key) as? [String: Any],
                   let war = WarParser.summarize(detail, clanTag: tag, league: true) {
                    candidates.append(war)
                    if let active = WarParser.current(candidates, now: now), active.state == "inWar" { return WarCache(fetched: now, war: active, note: "") }
                }
            }
        } catch WarAPIError.response(404) {
            if currentDenied { throw WarAPIError.response(403) }
        }
        let selected = WarParser.current(candidates, now: now)
        return WarCache(fetched: now, war: selected, note: selected == nil ? "暂无进行中的部落对战" : "")
    }
}
