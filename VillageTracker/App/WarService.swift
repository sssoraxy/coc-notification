import Foundation

@MainActor
final class WarService {
    static let shared = WarService()
    private let client = WarAPIClient()
    func refresh(force: Bool = false) async throws {
        let snapshot = try SharedStore.load()
        var checked = Set<String>()
        for account in snapshot.orderedAccounts {
            try Task.checkCancellation()
            var clan = account.clan
            if force || account.clanChecked == nil || Date().timeIntervalSince(account.clanChecked!) > 21600 {
                do {
                    let player = try await client.player(account.tag, key: APIKeyStore.read())
                    try Task.checkCancellation()
                    clan = player.clan
                    try SharedStore.update { database in
                        guard database.accounts[account.tag] != nil else { return }
                        database.accounts[account.tag]?.clan = clan
                        database.accounts[account.tag]?.gameName = player.name
                        database.accounts[account.tag]?.clanChecked = Date()
                        database.accounts[account.tag]?.networkError = nil
                    }
                } catch {
                    try TaskCancellation.check(error)
                    try SharedStore.update { $0.accounts[account.tag]?.networkError = networkMessage(error) }
                }
            }
            guard let clan, checked.insert(clan.tag).inserted else { continue }
            if !force, let cache = snapshot.wars[clan.tag], Date().timeIntervalSince(cache.fetched) < 600 { continue }
            do {
                let cache = try await client.war(clan.tag, key: APIKeyStore.read())
                try Task.checkCancellation()
                try SharedStore.update { database in
                    if cache.war == nil, cache.note.contains("暂未收录"),
                       var previous = database.wars[clan.tag], let war = previous.war, war.end > Date() {
                        previous.note = "本次公开查询未获得新数据，显示上次部落对战记录。"
                        database.wars[clan.tag] = previous
                    } else { database.wars[clan.tag] = cache }
                }
            } catch {
                try TaskCancellation.check(error)
                // A network outage does not discard the last known war or its reminders.
                try SharedStore.update { database in
                    if database.wars[clan.tag] != nil { database.wars[clan.tag]?.note = "更新失败：\(networkMessage(error))" }
                    else { database.wars[clan.tag] = WarCache(fetched: .distantPast, note: networkMessage(error)) }
                }
            }
        }
    }
    private func networkMessage(_ error: Error) -> String {
        if let error = error as? WarAPIError { return error.localizedDescription }
        return "暂时无法安全连接部落对战服务，请稍后刷新；已有记录会保留。"
    }
}
