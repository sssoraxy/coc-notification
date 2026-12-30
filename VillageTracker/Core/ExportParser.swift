import Foundation

enum ExportParser {
    static func number(_ value: Any?) -> Double {
        if let n = value as? NSNumber { return n.doubleValue.isFinite ? n.doubleValue : 0 }
        if let s = value as? String, let n = Double(s), n.isFinite { return n }
        return 0
    }
    static func int(_ value: Any?) -> Int { Int(min(Double(Int32.max), max(0, number(value)))) }
    static func classify(_ key: String) -> UpgradeCategory {
        let k = key.lowercased(), bb = k.hasSuffix("2")
        if ["units", "troops", "spells", "siege"].contains(where: k.hasPrefix) { return bb ? .starlab : .lab }
        if k.hasPrefix("pets") { return .pets }
        if ["buildings", "traps", "heroes", "walls", "guardians"].contains(where: k.hasPrefix) { return bb ? .bb : .builder }
        return bb ? .bb : .other
    }

    static func parse(_ text: String, now: Date = Date(), matchingTag: String? = nil) throws -> Account {
        guard let data = text.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8), data.count <= 10_000_000,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rawTag = json["tag"] as? String else {
            throw TrackerError.message("请粘贴游戏「设置 → 更多设置 → 数据导出」复制的完整 JSON。")
        }
        let tag = "#" + rawTag.trimmingCharacters(in: .whitespacesAndNewlines).uppercased().replacingOccurrences(of: "#", with: "")
        guard tag.count > 1, tag.count <= 30, tag.dropFirst().allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              json.keys.contains(where: { ["buildings", "buildings2", "units", "heroes", "traps", "pets"].contains($0) && json[$0] is [Any] }) else {
            throw TrackerError.message("这不是村庄数据导出：缺少有效玩家标签或建筑、兵种列表。")
        }
        if let matchingTag, tag != matchingTag {
            throw TrackerError.message("剪贴板属于 \(tag)，请复制当前村庄 \(matchingTag) 的最新导出后再同步。")
        }
        var timestamp = number(json["timestamp"])
        if timestamp == 0 { timestamp = floor(now.timeIntervalSince1970) }
        if timestamp > 1e12 { timestamp = floor(timestamp / 1000) }
        guard timestamp > 0, timestamp <= now.timeIntervalSince1970 + 300 else {
            throw TrackerError.message("导出时间无效或晚于当前时间，请检查设备时间并重新导出。")
        }
        let exported = Date(timeIntervalSince1970: timestamp)
        var account = Account(tag: tag, name: tag, lastExport: exported, updated: now, upgrades: [])
        account.bobUnlocked = false
        for key in json.keys.sorted() {
            guard let rows = json[key] as? [[String: Any]] else { continue }
            for row in rows {
                let id = int(row["data"]), level = int(row["lvl"]), timer = number(row["timer"])
                if key == "buildings" {
                    if id == 1000015 { account.huts += timer > 0 ? 1 : max(1, int(row["cnt"])) }
                    if id == 1000064, level > 0 { account.bobUnlocked = true }
                    if id == 1000001 { account.townHall = max(account.townHall ?? 0, level) }
                }
                if key == "buildings2", id == 1000034 { account.builderHall = max(account.builderHall ?? 0, level) }
                if key == "buildings2", id == 1000065, level >= 5 { account.bobUnlocked = true }
                if key == "buildings2", id == 1000039, level > 0 { account.clockTower = ClockTower(level: level) }
                guard timer > 0, timer <= 10 * 365 * 86400, id > 0 else { continue }
                let helperTimer = max(0, min(number(row["helper_timer"]), 86400))
                var item = Upgrade(id: "", dataID: id, level: level, targetLevel: level + 1, source: key,
                                   category: classify(key), rawSeconds: timer, end: exported.addingTimeInterval(timer), duration: timer)
                item.geared = row.contains { $0.key.lowercased().contains("gear") && number($0.value) != 0 }
                item.supercharge = row.contains { $0.key.lowercased().contains("supercharge") && !($0.value is NSNull) }
                item.goblin = row.contains { $0.key.lowercased().contains("goblin") && number($0.value) != 0 }
                let helperRecurrent = number(row["helper_recurrent"]) != 0
                item.helperAssigned = helperRecurrent || helperTimer > 0
                item.helperEnd = helperTimer > 0 ? exported.addingTimeInterval(helperTimer) : nil
                item.helperRecurrent = helperRecurrent
                account.upgrades.append(item)
            }
        }
        account.upgrades.sort { $0.end < $1.end }
        var occurrences: [String: Int] = [:]
        for index in account.upgrades.indices {
            let item = account.upgrades[index], key = "\(item.dataID)_\(item.targetLevel)_\(item.source)"
            occurrences[key, default: 0] += 1
            account.upgrades[index].id = "\(key)_\(occurrences[key]!)"
        }
        let exportedBoosts = json["boosts"] as? [String: Any] ?? [:]
        let clockCooldown = max(0, min(number(exportedBoosts["clocktower_cooldown"] ?? exportedBoosts["clock_tower_cooldown"] ?? exportedBoosts["clockTowerCooldown"]), 365 * 86400))
        let clockBoost = max(0, min(number(exportedBoosts["clocktower_boost"] ?? exportedBoosts["clock_tower_boost"] ?? exportedBoosts["clockTowerBoost"]), 365 * 86400))
        if clockCooldown > 0 || clockBoost > 0 || account.clockTower != nil {
            account.clockTower = ClockTower(level: account.clockTower?.level ?? 1,
                cooldownEnd: clockCooldown > 0 ? exported.addingTimeInterval(clockCooldown) : nil,
                boostEnd: clockBoost > 0 ? exported.addingTimeInterval(clockBoost) : nil)
        }
        for (key, value) in exportedBoosts {
            if ["clocktower_cooldown", "clock_tower_cooldown", "clockTowerCooldown", "clocktower_boost", "clock_tower_boost", "clockTowerBoost"].contains(key) { continue }
            let seconds = min(number(value), 365 * 86400)
            guard seconds > 0 else { continue }
            if let kind = BoostKind.from(exportKey: key) {
                account.boosts.append(Boost(kind: kind, start: exported, end: exported.addingTimeInterval(seconds)))
            } else { account.unknownBoosts[key] = seconds }
        }
        let helperIDs = [
            93000000: "apprentice", 93000001: "assistant", 93000002: "alchemist",
            124000000: "apprentice", 124000001: "assistant", 124000002: "alchemist"
        ]
        for row in json["helpers"] as? [[String: Any]] ?? [] {
            guard let kind = helperIDs[int(row["data"])] else { continue }
            let cooldown = min(number(row["helper_cooldown"]), 365 * 86400)
            let cooldownKnown = row["helper_cooldown"].map { !($0 is NSNull) } ?? false
            account.helpers[kind] = Helper(level: max(1, int(row["lvl"])),
                                           cooldownEnd: cooldown > 0 ? exported.addingTimeInterval(cooldown) : nil,
                                           cooldownKnown: cooldownKnown)
        }
        account.name = account.defaultName
        return account
    }

    @discardableResult
    static func merge(_ parsed: Account, into database: inout Database) -> Bool {
        var account = parsed
        if let previous = database.accounts[account.tag] {
            guard account.lastExport > previous.lastExport else { return false }
            account.automaticName = previous.automaticName
            account.customBuilders = previous.customBuilders
            account.extraBuilderSlots = previous.extraBuilderSlots
            account.extraResearchSlots = previous.extraResearchSlots
            account.notificationSettings = previous.notificationSettings
            // Unlocking B.O.B. is permanent, even if a later partial export omits its hut.
            if previous.bobUnlocked == true { account.bobUnlocked = true }
            account.clan = previous.clan
            account.clanChecked = previous.clanChecked
            account.gameName = previous.gameName
            account.townHall = account.townHall ?? previous.townHall
            account.builderHall = account.builderHall ?? previous.builderHall
            if account.huts == 0 { account.huts = previous.huts }
            account.name = previous.automaticName ? account.defaultName : previous.name
            var used = Set<Int>()
            for index in account.upgrades.indices {
                let item = account.upgrades[index]
                if let old = previous.upgrades.indices.first(where: {
                    !used.contains($0) && previous.upgrades[$0].dataID == item.dataID && previous.upgrades[$0].targetLevel == item.targetLevel && previous.upgrades[$0].category == item.category
                }) {
                    used.insert(old)
                    let previousItem = previous.upgrades[old]
                    // A longer timer cannot inherit a shorter item's known total.
                    if previousItem.duration >= item.duration {
                        account.upgrades[index].duration = previousItem.duration
                        account.upgrades[index].durationEstimated = previousItem.durationEstimated
                    }
                }
            }
        }
        BoostEngine.recompute(&account)
        database.accounts[account.tag] = account
        return true
    }
}
