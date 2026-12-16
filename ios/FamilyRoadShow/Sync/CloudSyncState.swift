import Foundation

/// What iCloud Sync remembers between launches, kept in one small file (Application Support/FamilyRoadShow/Sync). Losing
/// it is safe: the next launch merges the library with iCloud again from scratch, and nothing is ever deleted
/// because of a missing state file.
struct SyncCachedRecord: Codable, Equatable {
    /// Fingerprint of the record as iCloud last had it (what this device last sent, or last received).
    var hash: String
    /// The change tag CloudKit needs to update the record later.
    var systemFields: Data?
}

struct CloudSyncState: Codable {
    /// nil until the reader (or a fresh install) decides. true = sync on; false = the reader turned it off.
    var userWantsSync: Bool?
    /// An existing reader has not yet answered the "stories can now sync with iCloud" card in My Stories.
    var noticePending = false
    /// The iCloud account on this phone changed, so sync stopped until the reader confirms.
    var pausedForAccountChange = false
    /// Which iCloud account the cache below belongs to.
    var accountName: String?
    /// The sync engine's own bookmark (which changes it has already seen).
    var engineState: Data?
    /// Zones this device has created (or asked to create) in iCloud: one per story, plus "account".
    var zones: Set<String> = []
    /// Per zone, per record name: what iCloud has.
    var cache: [String: [String: SyncCachedRecord]] = [:]
    /// Parts that arrived before the part they follow (or their chapter), per zone, waiting to be placed.
    var orphans: [String: [UUID: SyncPart]] = [:]
    var lastSync: Date?
    /// The first full download has finished on this device.
    var firstFetchDone = false
    /// Name of the backup copy made before the first upload of an existing library.
    var backupName: String?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        userWantsSync = try c.decodeIfPresent(Bool.self, forKey: .userWantsSync)
        noticePending = try c.decodeIfPresent(Bool.self, forKey: .noticePending) ?? false
        pausedForAccountChange = try c.decodeIfPresent(Bool.self, forKey: .pausedForAccountChange) ?? false
        accountName = try c.decodeIfPresent(String.self, forKey: .accountName)
        engineState = try c.decodeIfPresent(Data.self, forKey: .engineState)
        zones = try c.decodeIfPresent(Set<String>.self, forKey: .zones) ?? []
        cache = try c.decodeIfPresent([String: [String: SyncCachedRecord]].self, forKey: .cache) ?? [:]
        orphans = try c.decodeIfPresent([String: [UUID: SyncPart]].self, forKey: .orphans) ?? [:]
        lastSync = try c.decodeIfPresent(Date.self, forKey: .lastSync)
        firstFetchDone = try c.decodeIfPresent(Bool.self, forKey: .firstFetchDone) ?? false
        backupName = try c.decodeIfPresent(String.self, forKey: .backupName)
    }

    private enum Keys: String, CodingKey {
        case userWantsSync, noticePending, pausedForAccountChange, accountName, engineState, zones, cache, orphans
        case lastSync, firstFetchDone, backupName
    }

    /// Forgets everything about what is in iCloud (used when the account changes or the reader removes their data).
    mutating func forgetCloudBookkeeping() {
        engineState = nil
        zones = []
        cache = [:]
        orphans = [:]
        lastSync = nil
        firstFetchDone = false
    }
}

enum CloudSyncStorage {
    private static var url: URL { RoadGamePersistence.syncDirectory.appendingPathComponent("sync-state.json") }

    /// nil when there is no state file (first launch with iCloud Sync) or it cannot be read.
    static func load() -> CloudSyncState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CloudSyncState.self, from: data)
    }

    static func save(_ state: CloudSyncState) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
