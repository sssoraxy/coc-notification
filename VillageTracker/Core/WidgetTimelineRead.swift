import CryptoKit
import Foundation

struct WidgetTimelineRead: Codable {
    var date: Date
    var groupID: String
    var accounts: Int
    var bundleID: String
    var kind: String?
    var stage: String?
    var error: String?
    var build: String?
    var revision: Data?

    // A merge only accepts a newer export for its village. Include every
    // displayed village, not the maximum timestamp across unrelated accounts.
    // Keep player tags and export contents out of the widget diagnostics.
    static func revision(family: Int, identifier: String, database: Database) -> Data {
        let tag = WidgetAccountSelection.tag(for: identifier, in: database)
        let tags = tag.map { [$0] } ?? database.accounts.keys.sorted()
        var key = "\(family)|\(identifier)"
        for tag in tags {
            guard let account = database.accounts[tag] else { continue }
            key += "|\(tag):\(account.lastExport.timeIntervalSinceReferenceDate.bitPattern)"
        }
        return Data(SHA256.hash(data: Data(key.utf8)))
    }

    func confirmsConfiguredTimeline(since request: Date, build: String?, database: Database,
                                    cards: [(family: Int, identifier: String?)]) -> Bool {
        // The last read is per kind, so it cannot confirm multiple cards. An
        // old timeline can finish after a commit; its completion time alone is
        // not proof it read the new data.
        guard cards.count == 1, let card = cards.first, let identifier = card.identifier,
              kind == "configurable", stage == "timeline", error == nil, date >= request,
              let build, self.build == build, accounts > 0, accounts == database.accounts.count else { return false }
        return revision == Self.revision(family: card.family, identifier: identifier, database: database)
    }
}
