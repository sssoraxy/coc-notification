import Foundation
import Darwin

// The app and its import intent are the writers. WidgetKit reads only the
// atomically published copy in the mutually authorized App Group.
struct DatabaseStore {
    let localDirectory: URL
    let sharedDirectory: URL?

    struct Snapshot {
        var database: Database?
        var widgetSynced: Bool

        // Older background refreshes could write an empty fallback file. Only
        // cancel reminders for a known account state or an explicit removal.
        var notificationDatabase: Database? {
            guard let database, database.hasAccountHistory else { return nil }
            return database
        }
    }

    struct WidgetSnapshot {
        enum Source { case shared, backup, missing }
        var database: Database
        let source: Source
    }

    // A widget may start between installation and the app publishing its local
    // copy. An existing primary, even an intentional empty one, always wins.
    static func readForWidget(in directory: URL) throws -> WidgetSnapshot {
        if let database = try read(in: directory) {
            // Older versions could save an empty fallback during a failed
            // launch. Request a retry without restoring any deleted accounts.
            return WidgetSnapshot(database: database, source: database.hasAccountHistory ? .shared : .missing)
        }
        // Only mirrored backups exclude accounts removed by the user.
        if let backup = try read(in: directory, file: "database.backup.json"),
           backup.version >= mirroredVersion, !backup.accounts.isEmpty {
            return WidgetSnapshot(database: backup, source: .backup)
        }
        return WidgetSnapshot(database: Database(), source: .missing)
    }

    // Version 1 could have independent edits in either directory. After the first
    // reconciliation, the local copy is authoritative, including account deletions.
    fileprivate static let mirroredVersion = 2
    private static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]

    func load() throws -> Snapshot {
        try update { _ in }.snapshot
    }

    func update<T>(_ operation: (inout Database) throws -> T) throws -> (value: T, snapshot: Snapshot) {
        // Use the same lock even when App Group availability changes between calls.
        try FileManager.default.createDirectory(at: localDirectory, withIntermediateDirectories: true)
        let descriptor = open(localDirectory.appendingPathComponent("database.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw TrackerError.message("无法锁定数据文件。") }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw TrackerError.message("数据正在写入，请稍后重试。") }
        defer { flock(descriptor, LOCK_UN) }

        let local = try Self.read(in: localDirectory)
        var shared: Database?
        var destination = sharedDirectory
        if let sharedDirectory {
            do {
                shared = try Self.read(in: sharedDirectory)
            } catch {
                guard let local, local.hasAccountHistory else { throw error }
                // Keep unreadable files and newer schemas intact. Only an
                // authoritative local copy may replace malformed shared JSON.
                if local.version < Self.mirroredVersion || !Self.preserveMalformedJSON(in: sharedDirectory) {
                    destination = nil
                }
            }
        }

        let existing = try resolve(local: local, shared: shared)
        let initial = existing ?? Database()
        var database = initial
        let value = try operation(&database)
        if database == Database(), initial == database, local?.hasAccountHistory != true {
            return (value, Snapshot(database: nil, widgetSynced: destination != nil))
        }

        if initial.version < Self.mirroredVersion, destination == nil {
            var removed = initial.pendingRemovals ?? []
            removed.formUnion(initial.accounts.keys)
            removed.subtract(database.accounts.keys)
            database.pendingRemovals = removed.isEmpty ? nil : removed
        }
        if destination != nil, database.hasAccountHistory || initial.hasAccountHistory {
            database.version = max(database.version, Self.mirroredVersion)
            database.pendingRemovals = nil
        }
        try save(database, in: localDirectory, replacing: local)
        guard let destination else { return (value, Snapshot(database: database, widgetSynced: false)) }
        do {
            try save(database, in: destination, replacing: shared, mirror: true)
            return (value, Snapshot(database: database, widgetSynced: true))
        } catch {
            // Retry publishing the committed state on the next foreground load or explicit sync.
            return (value, Snapshot(database: database, widgetSynced: false))
        }
    }

    static func read(in directory: URL, file: String = "database.json") throws -> Database? {
        do {
            let data = try Data(contentsOf: directory.appendingPathComponent(file))
            return try JSONDecoder().decode(Database.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw TrackerError.message("无法读取村庄数据，已保留原文件和提醒。请稍后重试。\n\(error.localizedDescription)")
        }
    }

    private static func preserveMalformedJSON(in directory: URL) -> Bool {
        let file = directory.appendingPathComponent("database.json")
        guard let data = try? Data(contentsOf: file),
              (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) == nil else { return false }
        let archive = directory.appendingPathComponent("database.corrupt-\(UUID().uuidString).json")
        return (try? data.write(to: archive, options: writeOptions)) != nil
    }

    private func resolve(local: Database?, shared: Database?) throws -> Database? {
        if let local, local.version >= Self.mirroredVersion { return local }
        if let local, let shared, let sharedDirectory {
            return try mergeLegacy(local: local, shared: shared, directory: sharedDirectory)
        }
        if let current = local ?? shared { return current }

        // The local backup is the previous revision, filtered for removals.
        // A later shared mirror includes additions too. An older one may still
        // contain accounts removed while sharing was unavailable.
        let file = "database.backup.json"
        let backup = try Self.read(in: localDirectory, file: file)
        guard let sharedDirectory else { return backup }
        guard let backup else { return try Self.read(in: sharedDirectory, file: file) }
        func modified(_ directory: URL) -> Date? {
            try? directory.appendingPathComponent(file).resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        }
        guard let localDate = modified(localDirectory), let sharedDate = modified(sharedDirectory),
              sharedDate > localDate, let mirror = try? Self.read(in: sharedDirectory, file: file),
              mirror.version >= Self.mirroredVersion else { return backup }
        return mirror
    }

    private func mergeLegacy(local: Database, shared: Database, directory: URL) throws -> Database {
        let marker = directory.appendingPathComponent("local-migration-complete")
        let migratedAt: Date?
        do {
            migratedAt = try marker.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        } catch CocoaError.fileReadNoSuchFile {
            migratedAt = nil
        }
        if shared.accounts.isEmpty, migratedAt == nil, !local.accounts.isEmpty { return local }

        var merged = shared
        for tag in local.pendingRemovals ?? [] { merged.accounts.removeValue(forKey: tag) }
        merged.pendingRemovals = local.pendingRemovals
        if let selected = merged.settings.widgetAccountTag, merged.accounts[selected] == nil {
            WidgetAccountSelection.select(nil, in: &merged)
        }
        for (tag, candidate) in local.accounts {
            let previouslyMigrated = migratedAt.map { candidate.updated <= $0 } ?? false
            guard let current = shared.accounts[tag] else {
                // An already migrated village absent from the shared database may
                // have been removed. Only import it again after a new local export.
                if !previouslyMigrated { merged.accounts[tag] = candidate }
                continue
            }
            let newerExport = candidate.lastExport > current.lastExport
            if previouslyMigrated && !newerExport { continue }
            if newerExport {
                // Reuse normal import rules for custom builders, notification preferences and unlocks.
                ExportParser.merge(candidate, into: &merged)
            }
            guard var account = merged.accounts[tag] else { continue }
            let editedSameExport = candidate.lastExport == current.lastExport && candidate.updated > current.updated
            if editedSameExport || (!candidate.automaticName && (newerExport || current.automaticName)) {
                account.automaticName = candidate.automaticName
                account.name = candidate.automaticName ? account.defaultName : candidate.name
            }
            merged.accounts[tag] = account
        }
        return merged
    }

    private func save(_ database: Database, in directory: URL, replacing previous: Database?, mirror: Bool = false) throws {
        guard mirror || previous != database else { return }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(database)
        let backupURL = directory.appendingPathComponent("database.backup.json")
        if mirror {
            // Upgrade a missing or stale backup even when the primary is current.
            if (try? Data(contentsOf: backupURL)) != data {
                try data.write(to: backupURL, options: Self.writeOptions)
            }
        } else if var backup = previous {
            backup.accounts = backup.accounts.filter { database.accounts[$0.key] != nil }
            try encoder.encode(backup).write(to: backupURL, options: Self.writeOptions)
        }
        if previous != database {
            try data.write(to: directory.appendingPathComponent("database.json"), options: Self.writeOptions)
        }
    }
}

private extension Database {
    var hasAccountHistory: Bool {
        version >= DatabaseStore.mirroredVersion || !accounts.isEmpty || pendingRemovals != nil
    }
}
