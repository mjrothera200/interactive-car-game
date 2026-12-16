import Foundation
import CloudKit
import SwiftUI
import UIKit

extension Notification.Name {
    /// The local plan-usage numbers (Keychain) changed because of a purchase or a used story/cover.
    static let usageVaultWritten = Notification.Name("FamilyRoadShow.usageVaultWritten")
    /// iCloud Sync raised the local plan-usage numbers to match another device's.
    static let usageVaultMerged = Notification.Name("FamilyRoadShow.usageVaultMerged")
}

/// What the Settings screen says about iCloud Sync.
enum CloudSyncStatus: Equatable {
    case off
    /// An existing reader has not answered the notice yet; nothing has been uploaded.
    case needsDecision
    case starting
    /// First download after a (re)install: stories are coming back from iCloud.
    case restoring
    case syncing
    case upToDate
    case noAccount
    case restricted
    case unavailable
    case quotaFull
    case pausedAccountChanged
    case error(String)
}

/// Syncs the story library through the reader's own private iCloud (CloudKit) with `CKSyncEngine`. Nothing goes to a
/// Three Coves server: the data lives in the reader's iCloud account and is end-to-end protected in transit by Apple.
///
/// How it works, in short (the design doc has the long version):
///  - Each story is a CloudKit zone of small records (story, setup, work, chapters, parts, cover, extras, history events).
///  - Local changes are found by comparing a fingerprint of every record with the fingerprint iCloud last had
///    (`CloudSyncState.cache`); only differing records are sent.
///  - Changes from iCloud are merged record by record. If both sides changed a record, the newer edit wins. If two
///    devices continued the same story at once, the newer line stays the story and the other is kept as a copy.
///  - Deleting a story moves it to Recently Deleted (still synced); it is erased everywhere after 7 days.
///  - Plan usage numbers are synced too, always taking the larger number, so a plan's allowance cannot be reset by
///    reinstalling or by using another device.
@MainActor
final class CloudSyncManager: ObservableObject {
    static let shared = CloudSyncManager()

    @Published private(set) var status: CloudSyncStatus = .off
    @Published private(set) var lastSync: Date?
    /// True while an existing reader still has to answer the notice card in My Stories.
    @Published private(set) var noticePending = false
    /// True when sync is switched on (the Settings toggle).
    @Published private(set) var syncOn = false
    /// A short note for the Settings screen when something needs the reader's attention.
    @Published private(set) var lastProblem: String?

    private weak var appState: AppState?
    private var state = CloudSyncState()
    private var engine: CKSyncEngine?
    private let delegate = CloudSyncDelegate()
    private var started = false

    // Changes arriving from iCloud are collected here and applied together when the fetch finishes.
    private var isFetching = false
    private var fetchStartedAt = Date.distantPast
    private var pendingEngineState: Data?
    private var fetchedRecords: [UUID: [CKRecord]] = [:]
    private var fetchedDeletions: [UUID: [(name: String, type: String)]] = [:]
    private var accountRecords: [CKRecord] = []
    private var accountDeletions: [(name: String, type: String)] = []
    private var deletedZones: [CKRecordZone.ID] = []

    private var isApplyingRemote = false
    private var changedWhileFetching = false
    private var reconcileTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    private var sentHashes: [CKRecord.ID: String] = [:]
    /// Downloaded pictures kept until a fetch is applied (see `keepPicture`).
    private var tempFiles: [URL] = []
    /// Pictures written for uploads. Each one is deleted only when the engine reports THAT file as sent (or failed),
    /// never by an unrelated event: a fetch finishing or another batch completing used to delete files that a
    /// still-queued upload needed, giving "Asset File Not Found" (CKError 16/3002).
    private var outgoingFiles: [CKRecord.ID: [URL]] = [:]

    private var container: CKContainer { CKContainer(identifier: SyncNames.containerID) }

    private init() {}

    // MARK: - Launch

    /// Called once when the app starts. Loads what was remembered and, if sync is on, starts the engine.
    func start(appState: AppState) async {
        guard !started else { return }
        started = true
        self.appState = appState
        guard AppConfig.iCloudSyncEnabled else { status = .off; return }
        delegate.manager = self

        if let loaded = CloudSyncStorage.load() {
            state = loaded
            // An earlier test build asked existing readers first; sync is simply on by default now.
            if state.userWantsSync == nil || state.noticePending {
                state.userWantsSync = state.userWantsSync ?? true
                state.noticePending = false
                persistNow()
            }
        } else {
            // Sync is on by default, for new and existing readers alike (iCloud is the reader's own private storage).
            // An existing library is backed up on this iPhone first (see `startEngine`), then merged with whatever
            // is already in this iCloud account; a new install brings back anything already there.
            state = CloudSyncState()
            state.userWantsSync = true
            persistNow()
        }
        appState.startHistoryForExistingStories()
        // The reader's author id, if an earlier launch already learned it, goes onto any story or part that lacks one
        // right away (before the first pass over the library); the lookup below then confirms it with iCloud.
        if let known = AuthorIdentity.current { appState.fillMissingAuthors(known) }
        publish()
        SyncLog.log("start: wants=\(String(describing: state.userWantsSync)) notice=\(state.noticePending) paused=\(state.pausedForAccountChange) zones=\(state.zones.count) firstFetchDone=\(state.firstFetchDone) stories=\(appState.storiesForSync.count)")

        NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.accountMayHaveChanged() }
        }
        NotificationCenter.default.addObserver(forName: .usageVaultWritten, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.libraryChanged() }
        }

        if state.userWantsSync == true {
            await startEngine()
        } else {
            status = state.noticePending ? .needsDecision : .off
        }
        Task { await resolveAuthorIdentity() }
    }

    /// Asks iCloud who the reader is (the CloudKit user id, which is not an email address or a name), remembers it,
    /// and puts it on every story and part that has no author yet. Works whether or not sync is switched on. Does
    /// nothing without an iCloud account or a connection; it is tried again at the next launch and account change.
    private func resolveAuthorIdentity() async {
        guard let appState else { return }
        guard (try? await container.accountStatus()) == .available else {
            SyncLog.log("author id: no iCloud account available")
            return
        }
        do {
            let userID = try await container.userRecordID().recordName
            AuthorIdentity.remember(userID)
            appState.fillMissingAuthors(userID)
            SyncLog.log("author id: known")
        } catch {
            SyncLog.log("author id: not available (\(error.localizedDescription))")
        }
    }

    /// The app came to the foreground.
    func appBecameActive() {
        appState?.purgeExpiredDeletedStories()
        guard started else { return }
        if let engine {
            Task { try? await engine.fetchChanges() }
        } else if state.userWantsSync == true, !state.pausedForAccountChange {
            Task { await startEngine() }
        }
    }

    private func publish() {
        syncOn = state.userWantsSync == true
        noticePending = state.noticePending
        lastSync = state.lastSync
    }

    // MARK: - Turning on and off

    /// The reader answered OK on the notice card, or switched the Settings toggle on.
    func turnOn() async {
        state.userWantsSync = true
        state.noticePending = false
        state.pausedForAccountChange = false
        lastProblem = nil
        persistNow()
        publish()
        await startEngine()
    }

    /// The reader switched sync off (or answered Turn Off on the notice card). Stories stay in iCloud until they
    /// choose "Remove my stories from iCloud".
    func turnOff() async {
        state.userWantsSync = false
        state.noticePending = false
        if let engine {
            // Leave a note in iCloud that sync was switched off on purpose, so a reinstall does not switch it back on.
            let id = CKRecord.ID(recordName: SyncNames.prefsRecordName, zoneID: SyncNames.accountZoneID)
            engine.state.add(pendingRecordZoneChanges: [.saveRecord(id)])
            try? await engine.sendChanges()
        }
        stopEngine()
        status = .off
        persistNow()
        publish()
    }

    /// Settings > iCloud Sync > Remove my stories from iCloud. Turns sync off and deletes every story zone and the
    /// account zone from the reader's iCloud. Stories on this iPhone are not touched. Returns whether it worked.
    func removeEverythingFromICloud() async -> Bool {
        stopEngine()
        state.userWantsSync = false
        state.noticePending = false
        do {
            let database = container.privateCloudDatabase
            let zones = try await database.allRecordZones()
            let ids = zones.map(\.zoneID).filter { $0.zoneName != CKRecordZone.default().zoneID.zoneName }
            if !ids.isEmpty {
                _ = try await database.modifyRecordZones(saving: [], deleting: ids)
            }
            state.forgetCloudBookkeeping()
            lastProblem = nil
            status = .off
            persistNow()
            publish()
            return true
        } catch {
            lastProblem = "Couldn't remove your stories from iCloud. Check your connection and try again."
            status = .off
            persistNow()
            publish()
            return false
        }
    }

    /// The iCloud account on this iPhone changed and the reader chose to sync with the new one.
    func resumeWithCurrentAccount() async {
        state.pausedForAccountChange = false
        state.accountName = nil
        state.forgetCloudBookkeeping()
        state.userWantsSync = true
        persistNow()
        publish()
        await startEngine()
    }

    // MARK: - Engine

    private func startEngine() async {
        guard engine == nil, let appState, state.userWantsSync == true, !state.pausedForAccountChange else { return }
        status = .starting
        let account: CKAccountStatus
        do {
            account = try await container.accountStatus()
        } catch {
            status = .unavailable
            return
        }
        SyncLog.log("startEngine: account status \(account.rawValue) (1 = available)")
        switch account {
        case .available: break
        case .noAccount: status = .noAccount; return
        case .restricted: status = .restricted; return
        default: status = .unavailable; return
        }

        let libraryIsEmpty = appState.soloStories.isEmpty && appState.togetherStories.isEmpty && appState.recentlyDeleted.isEmpty
        if !state.firstFetchDone && libraryIsEmpty {
            await adoptCloudPreference()
            guard state.userWantsSync == true else { status = .off; publish(); return }
        }
        if state.backupName == nil && !libraryIsEmpty {
            state.backupName = StoryPersistence.backUpLibrary() ?? "none"
            persistNow()
        }
        guard engine == nil else { return }

        var serialization: CKSyncEngine.State.Serialization?
        if let data = state.engineState {
            serialization = try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: data)
        }
        var configuration = CKSyncEngine.Configuration(database: container.privateCloudDatabase,
                                                       stateSerialization: serialization, delegate: delegate)
        configuration.automaticallySync = true
        let created = CKSyncEngine(configuration)
        engine = created
        SyncLog.log("engine started (saved state: \(serialization != nil ? "yes" : "none"))")
        purgeStaleOutgoingFiles()
        UIApplication.shared.registerForRemoteNotifications()
        status = (!state.firstFetchDone && libraryIsEmpty) ? .restoring : .syncing
        reconcileNow()
        // Ask iCloud for anything that changed while the app was closed. A push only reaches an app that is running,
        // and the foreground check in `appBecameActive()` can happen before the engine exists, so without this a
        // launch could show a stale library until the next push.
        Task {
            SyncLog.log("launch: fetching changes")
            try? await created.fetchChanges()
        }
    }

    private func stopEngine() {
        reconcileTask?.cancel()
        engine = nil
        isFetching = false
        fetchedRecords = [:]
        fetchedDeletions = [:]
        accountRecords = []
        accountDeletions = []
        deletedZones = []
        removeTempFiles()
        removeAllOutgoingFiles()
    }

    /// On a fresh install with an empty library: if this iCloud account already holds stories, look for the note
    /// left when sync was switched off on purpose.
    private func adoptCloudPreference() async {
        let database = container.privateCloudDatabase
        do {
            let zones = try await database.allRecordZones()
            guard zones.contains(where: { SyncNames.storyID(of: $0.zoneID) != nil }) else { return }
            let id = CKRecord.ID(recordName: SyncNames.prefsRecordName, zoneID: SyncNames.accountZoneID)
            if let record = try? await database.record(for: id), (record["syncOff"] as? Int) == 1 {
                state.userWantsSync = false
                persistNow()
                publish()
            }
        } catch {
            // No answer (offline): carry on as if sync is wanted; the engine retries on its own.
        }
    }

    private func accountMayHaveChanged() async {
        await resolveAuthorIdentity()
        guard started, state.userWantsSync == true, !state.pausedForAccountChange else { return }
        if engine == nil {
            await startEngine()
            return
        }
        if let status = try? await container.accountStatus(), status != .available {
            stopEngine()
            self.status = status == .noAccount ? .noAccount : .unavailable
        }
    }

    // MARK: - Finding local changes

    /// AppState calls this whenever the library changes (and usage numbers change). Waits a moment so a burst of
    /// changes becomes one pass.
    func libraryChanged() {
        guard engine != nil, !isApplyingRemote else { return }
        reconcileTask?.cancel()
        reconcileTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            self?.reconcileNow()
        }
    }

    private func orphanParts(for zoneName: String) -> [SyncPart] {
        guard let waiting = state.orphans[zoneName] else { return [] }
        return Array(waiting.values)
    }

    private func parts(of story: Story) -> StoryParts {
        var parts = StoryParts(story: story)
        for orphan in orphanParts(for: story.id.uuidString) where parts.parts[orphan.id] == nil {
            parts.parts[orphan.id] = orphan
        }
        return parts
    }

    /// Compares every record this device should have in iCloud with what iCloud last had, and queues the
    /// differences (newest story first).
    private func reconcileNow() {
        guard let engine, let appState, state.userWantsSync == true else { return }
        if isFetching {
            if Date().timeIntervalSince(fetchStartedAt) < 120 { changedWhileFetching = true; return }
            isFetching = false
        }

        var byID: [UUID: Story] = [:]
        for story in appState.storiesForSync { byID[story.id] = story }
        let stories = byID.values.sorted { $0.updatedAt > $1.updatedAt }

        var recordChanges: [CKSyncEngine.PendingRecordZoneChange] = []
        var databaseChanges: [CKSyncEngine.PendingDatabaseChange] = []

        if !state.zones.contains(SyncNames.accountZoneName) {
            databaseChanges.append(.saveZone(CKRecordZone(zoneID: SyncNames.accountZoneID)))
            state.zones.insert(SyncNames.accountZoneName)
        }

        var liveZones = Set<String>()
        for story in stories {
            let zoneName = story.id.uuidString
            let zoneID = SyncNames.storyZoneID(story.id)
            liveZones.insert(zoneName)
            if !state.zones.contains(zoneName) {
                databaseChanges.append(.saveZone(CKRecordZone(zoneID: zoneID)))
                state.zones.insert(zoneName)
            }
            let drafts = parts(of: story).drafts()
            let cached = state.cache[zoneName] ?? [:]
            for (name, draft) in drafts where cached[name]?.hash != draft.hash {
                recordChanges.append(.saveRecord(CKRecord.ID(recordName: name, zoneID: zoneID)))
            }
            for name in cached.keys where drafts[name] == nil {
                recordChanges.append(.deleteRecord(CKRecord.ID(recordName: name, zoneID: zoneID)))
            }
        }

        // Stories that are gone from this device (erased from Recently Deleted): erase them from iCloud too.
        let gone = state.zones.filter { UUID(uuidString: $0) != nil && !liveZones.contains($0) }
        if gone.count > 3 && gone.count * 2 > state.zones.count {
            // Far more than a reader could have erased by hand: more likely the library failed to load. Do nothing.
            lastProblem = "Sync paused: your library looks unexpectedly empty, so nothing was removed from iCloud."
        } else {
            for zoneName in gone {
                guard let id = UUID(uuidString: zoneName) else { continue }
                databaseChanges.append(.deleteZone(SyncNames.storyZoneID(id)))
                state.zones.remove(zoneName)
                state.cache[zoneName] = nil
                state.orphans[zoneName] = nil
            }
        }

        recordChanges.append(contentsOf: usageChanges())

        SyncLog.log("reconcile: \(stories.count) stories, queued \(recordChanges.count) record changes, \(databaseChanges.count) zone changes")
        if !databaseChanges.isEmpty { engine.state.add(pendingDatabaseChanges: databaseChanges) }
        if !recordChanges.isEmpty { engine.state.add(pendingRecordZoneChanges: recordChanges) }
        if !databaseChanges.isEmpty || !recordChanges.isEmpty {
            if status == .upToDate || status == .starting { status = .syncing }
        } else if status == .syncing || status == .starting {
            refreshIdleStatus()
        }
        scheduleSave()
    }

    private func usageChanges() -> [CKSyncEngine.PendingRecordZoneChange] {
        let zone = SyncNames.accountZoneID
        let entries = UsageKeychain.allEntries()
        let cached = state.cache[SyncNames.accountZoneName] ?? [:]
        var out: [CKSyncEngine.PendingRecordZoneChange] = []
        for (grantID, entry) in entries {
            let draft = usageDraft(grantID, entry)
            if cached[draft.recordName]?.hash != draft.hash {
                out.append(.saveRecord(CKRecord.ID(recordName: draft.recordName, zoneID: zone)))
            }
        }
        for name in cached.keys where name.hasPrefix(SyncNames.usagePrefix) {
            if entries[String(name.dropFirst(SyncNames.usagePrefix.count))] == nil {
                out.append(.deleteRecord(CKRecord.ID(recordName: name, zoneID: zone)))
            }
        }
        let prefs = prefsDraft()
        if cached[prefs.recordName]?.hash != prefs.hash {
            out.append(.saveRecord(CKRecord.ID(recordName: prefs.recordName, zoneID: zone)))
        }
        return out
    }

    private func usageDraft(_ grantID: String, _ entry: UsageKeychain.Entry) -> SyncDraft {
        var fields: [String: SyncValue] = [
            "storiesUsed": .int(entry.storiesUsed),
            "coversUsed": .int(entry.coversUsed),
            "expires": SyncValue.moment(entry.expires)
        ]
        // Which plan the grant belongs to, and the kind of story it allows, so the record can be read in the CloudKit
        // Console. For reading only: these are not compared, and the counts above are what the app acts on. A Cover
        // Art Only grant allows no stories, so it has no story type.
        if let planText = entry.planID, !planText.isEmpty {
            fields["planID"] = .string(planText)
            if let plan = PlanID(rawValue: planText), let type = PlanCatalog.plan(for: plan).storyType {
                fields["storyType"] = .string(type.rawValue)
            }
        }
        return SyncDraft(recordName: SyncNames.usageName(grantID), recordType: SyncNames.RecordType.usage, fields: fields)
    }

    private func prefsDraft() -> SyncDraft {
        SyncDraft(recordName: SyncNames.prefsRecordName, recordType: SyncNames.RecordType.prefs, fields: [
            "syncOff": .int(state.userWantsSync == false ? 1 : 0)
        ])
    }

    private func refreshIdleStatus() {
        guard let engine else { return }
        let waiting = engine.state.pendingRecordZoneChanges.count + engine.state.pendingDatabaseChanges.count
        status = waiting == 0 ? .upToDate : .syncing
    }

    // MARK: - Sending

    private struct PreparedBatch {
        var changes: [CKSyncEngine.PendingRecordZoneChange] = []
        var records: [CKRecord.ID: CKRecord] = [:]
    }

    fileprivate func nextBatch(_ context: CKSyncEngine.SendChangesContext, engine syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard let current = engine, current === syncEngine else { return nil }
        let scope = context.options.scope
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        guard !pending.isEmpty else { return nil }
        let prepared = prepareBatch(pending, engine: syncEngine)
        SyncLog.log("sending batch: \(prepared.changes.count) of \(pending.count) pending (\(prepared.records.count) saves)")
        guard !prepared.changes.isEmpty else { return nil }
        let records = prepared.records
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: prepared.changes) { id in records[id] }
    }

    private func prepareBatch(_ pending: [CKSyncEngine.PendingRecordZoneChange], engine syncEngine: CKSyncEngine) -> PreparedBatch {
        var batch = PreparedBatch()
        var stale: [CKSyncEngine.PendingRecordZoneChange] = []
        var memo: [UUID: [String: SyncDraft]] = [:]
        let usage = UsageKeychain.allEntries()
        var pictures = 0

        for change in pending {
            if batch.changes.count >= 100 { break }
            switch change {
            case .deleteRecord:
                batch.changes.append(change)
            case .saveRecord(let id):
                guard let draft = draft(for: id, usage: usage, memo: &memo) else { stale.append(change); continue }
                if draft.assetData != nil {
                    if pictures >= 3 { continue } // pictures are big; send a few at a time
                    pictures += 1
                }
                batch.records[id] = makeRecord(id: id, draft: draft)
                batch.changes.append(change)
                sentHashes[id] = draft.hash
            @unknown default:
                break
            }
        }
        if !stale.isEmpty { syncEngine.state.remove(pendingRecordZoneChanges: stale) }
        return batch
    }

    private func draft(for id: CKRecord.ID, usage: [String: UsageKeychain.Entry], memo: inout [UUID: [String: SyncDraft]]) -> SyncDraft? {
        let name = id.recordName
        if SyncNames.isAccountZone(id.zoneID) {
            if name == SyncNames.prefsRecordName { return prefsDraft() }
            if name.hasPrefix(SyncNames.usagePrefix) {
                let grantID = String(name.dropFirst(SyncNames.usagePrefix.count))
                return usage[grantID].map { usageDraft(grantID, $0) }
            }
            return nil
        }
        guard let storyID = SyncNames.storyID(of: id.zoneID), let story = appState?.storyForSync(storyID) else { return nil }
        if memo[storyID] == nil { memo[storyID] = parts(of: story).drafts() }
        return memo[storyID]?[name]
    }

    private func makeRecord(id: CKRecord.ID, draft: SyncDraft) -> CKRecord {
        var record: CKRecord?
        if let data = state.cache[id.zoneID.zoneName]?[id.recordName]?.systemFields,
           let restored = SyncCodec.record(fromSystemFields: data), restored.recordType == draft.recordType {
            record = restored
        }
        let target = record ?? CKRecord(recordType: draft.recordType, recordID: id)
        var assetURL: URL?
        if let pictureData = draft.assetData {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("ws-cover-\(UUID().uuidString).bin")
            if (try? pictureData.write(to: url, options: .atomic)) != nil {
                assetURL = url
                outgoingFiles[id, default: []].append(url)
            }
        }
        SyncCodec.fill(target, from: draft, assetURL: assetURL)
        return target
    }

    private func removeTempFiles() {
        for url in tempFiles { try? FileManager.default.removeItem(at: url) }
        tempFiles = []
    }

    /// Deletes the picture file that a record was uploaded with (or failed with), once the engine is done with it.
    /// The file the engine reports is the one removed; if the engine does not hand it back, the oldest file written
    /// for that record is (uploads of one record finish in the order they were prepared).
    private func releaseOutgoingFile(of record: CKRecord) {
        let id = record.recordID
        guard var urls = outgoingFiles[id], !urls.isEmpty else { return }
        let reported = (record["image"] as? CKAsset)?.fileURL
        let url = urls.first(where: { $0 == reported }) ?? urls[0]
        try? FileManager.default.removeItem(at: url)
        urls.removeAll { $0 == url }
        outgoingFiles[id] = urls.isEmpty ? nil : urls
    }

    private func removeAllOutgoingFiles() {
        for url in outgoingFiles.values.joined() { try? FileManager.default.removeItem(at: url) }
        outgoingFiles = [:]
    }

    /// Files left behind by an earlier run (a batch that was prepared but never sent) are removed after an hour.
    private func purgeStaleOutgoingFiles() {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory
        guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return }
        for name in names where name.hasPrefix("ws-cover-") {
            let url = dir.appendingPathComponent(name)
            if outgoingFiles.values.contains(where: { $0.contains(url) }) { continue }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let modified, Date().timeIntervalSince(modified) > 3600 { try? fm.removeItem(at: url) }
        }
    }

    // MARK: - Events from the engine

    fileprivate func handle(_ event: CKSyncEngine.Event, engine syncEngine: CKSyncEngine) {
        guard let current = engine, current === syncEngine else { return }
        SyncLog.log("event: \(String(describing: event).prefix(60))")
        switch event {
        case .stateUpdate(let update):
            if let data = try? JSONEncoder().encode(update.stateSerialization) {
                if isFetching {
                    pendingEngineState = data // saved only once the fetched changes have been applied
                } else {
                    state.engineState = data
                    scheduleSave()
                }
            }
        case .accountChange(let change):
            handleAccountChange(change.changeType)
        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions { deletedZones.append(deletion.zoneID) }
        case .fetchedRecordZoneChanges(let changes):
            collect(changes)
        case .sentDatabaseChanges(let sent):
            handleSentDatabaseChanges(sent)
        case .sentRecordZoneChanges(let sent):
            handleSentRecordChanges(sent)
        case .willFetchChanges:
            isFetching = true
            fetchStartedAt = Date()
            pendingEngineState = nil
            if !state.firstFetchDone, let appState, appState.soloStories.isEmpty, appState.togetherStories.isEmpty {
                status = .restoring
            } else if status != .quotaFull {
                status = .syncing
            }
        case .didFetchChanges:
            finishFetch()
        case .willSendChanges:
            if status != .restoring { status = .syncing }
        case .didSendChanges:
            state.lastSync = Date()
            lastSync = state.lastSync
            scheduleSave()
            switch status {
            case .quotaFull, .error, .noAccount, .restricted, .unavailable, .pausedAccountChanged, .off, .needsDecision:
                break // keep showing the problem (or the off state)
            default:
                refreshIdleStatus()
            }
        default:
            break
        }
    }

    private func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange.ChangeType) {
        switch change {
        case .signIn(let user):
            let name = user.recordName
            if let known = state.accountName, known != name {
                pauseForAccountChange()
            } else {
                state.accountName = name
                scheduleSave()
            }
        case .signOut:
            stopEngine()
            state.engineState = nil
            state.zones = []
            state.cache = [:]
            state.orphans = [:]
            state.firstFetchDone = false
            status = .noAccount
            persistNow()
        case .switchAccounts(_, let current):
            if let known = state.accountName, known == current.recordName {
                break
            }
            pauseForAccountChange()
        @unknown default:
            break
        }
    }

    /// A different iCloud account is now signed in. Nothing is sent or deleted until the reader says to continue; the
    /// stories on this iPhone stay exactly as they are.
    private func pauseForAccountChange() {
        stopEngine()
        state.pausedForAccountChange = true
        state.forgetCloudBookkeeping()
        status = .pausedAccountChanged
        persistNow()
    }

    private func collect(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) {
        for modification in changes.modifications {
            let record = modification.record
            keepPicture(of: record)
            let zone = record.recordID.zoneID
            if SyncNames.isAccountZone(zone) {
                accountRecords.removeAll { $0.recordID == record.recordID }
                accountDeletions.removeAll { $0.name == record.recordID.recordName }
                accountRecords.append(record)
            } else if let id = SyncNames.storyID(of: zone) {
                fetchedRecords[id, default: []].removeAll { $0.recordID == record.recordID }
                fetchedDeletions[id]?.removeAll { $0.name == record.recordID.recordName }
                fetchedRecords[id, default: []].append(record)
            }
        }
        for deletion in changes.deletions {
            let name = deletion.recordID.recordName
            let zone = deletion.recordID.zoneID
            if SyncNames.isAccountZone(zone) {
                accountRecords.removeAll { $0.recordID == deletion.recordID }
                accountDeletions.append((name, deletion.recordType))
            } else if let id = SyncNames.storyID(of: zone) {
                fetchedRecords[id]?.removeAll { $0.recordID == deletion.recordID }
                fetchedDeletions[id, default: []].append((name, deletion.recordType))
            }
        }
    }

    /// CloudKit deletes a downloaded picture soon after the event, so keep a copy until the fetch is applied.
    private func keepPicture(of record: CKRecord) {
        guard let asset = record["image"] as? CKAsset, let url = asset.fileURL else { return }
        let copy = StoryPersistence.syncDirectory.appendingPathComponent("incoming-\(UUID().uuidString).bin")
        if (try? FileManager.default.copyItem(at: url, to: copy)) != nil {
            record["image"] = CKAsset(fileURL: copy)
            tempFiles.append(copy)
        }
    }

    // MARK: - Applying what arrived

    private func finishFetch() {
        var unresolved = false
        SyncLog.log("fetch finished: \(fetchedRecords.values.reduce(0) { $0 + $1.count }) story records in \(fetchedRecords.count) stories, \(accountRecords.count) account records, \(deletedZones.count) deleted zones")

        for zoneID in deletedZones { zoneWasDeleted(zoneID) }
        deletedZones = []

        if !accountRecords.isEmpty || !accountDeletions.isEmpty {
            applyAccount(records: accountRecords, deletions: accountDeletions)
            accountRecords = []
            accountDeletions = []
        }

        let ids = Set(fetchedRecords.keys).union(fetchedDeletions.keys)
        for id in ids {
            if applyStoryChanges(id, records: fetchedRecords[id] ?? [], deletions: fetchedDeletions[id] ?? []) {
                fetchedRecords[id] = nil
                fetchedDeletions[id] = nil
            } else {
                unresolved = true // a story whose story and setup records have not arrived yet: kept for the next round
            }
        }

        // Only now is it safe to remember how far the engine has read (otherwise a crash could skip changes).
        if let data = pendingEngineState, !unresolved { state.engineState = data }
        pendingEngineState = nil
        state.firstFetchDone = true
        state.lastSync = Date()
        isFetching = false
        persistNow()
        publish()
        removeTempFiles()
        changedWhileFetching = false
        reconcileNow()
        refreshIdleStatus()
    }

    /// Merges the records fetched for one story into the local copy. Returns false (changing nothing) when the story
    /// is new here and its story and setup records have not arrived yet.
    private func applyStoryChanges(_ storyID: UUID, records: [CKRecord], deletions: [(name: String, type: String)]) -> Bool {
        guard let appState else { return false }
        let zoneName = storyID.uuidString
        var parts: StoryParts
        if let local = appState.storyForSync(storyID) {
            parts = self.parts(of: local)
        } else {
            guard let created = StoryParts.bootstrap(from: records) else {
                // The story and setup records have not both arrived: nothing to build a story from yet. (If it only
                // has deletions, there is nothing to do.)
                return records.isEmpty
            }
            parts = created
            for orphan in orphanParts(for: zoneName) { parts.parts[orphan.id] = orphan }
        }

        for record in records {
            let name = record.recordID.recordName
            let cachedHash = state.cache[zoneName]?[name]?.hash
            SyncMerge.merge(record, into: &parts, cachedHash: cachedHash)
            state.cache[zoneName, default: [:]][name] = SyncCachedRecord(
                hash: SyncCodec.hash(of: record), systemFields: SyncCodec.systemFields(of: record))
        }
        for (name, type) in deletions {
            SyncMerge.remove(recordName: name, recordType: type, from: &parts, cachedHash: state.cache[zoneName]?[name]?.hash)
            state.cache[zoneName]?[name] = nil
        }
        state.zones.insert(zoneName)

        let composed = parts.compose()
        SyncLog.log("apply \(zoneName.prefix(8)): \(records.count) records, \(deletions.count) deletions -> \(composed.story.fragmentCount) parts, forks \(composed.forks.count), held back \(composed.orphans.count)")
        state.orphans[zoneName] = composed.orphans.isEmpty ? nil : Dictionary(uniqueKeysWithValues: composed.orphans.map { ($0.id, $0) })

        isApplyingRemote = true
        defer { isApplyingRemote = false }
        if appState.storyForSync(composed.story.id) != composed.story {
            if AppConfig.logCoverArt {
                let local = appState.storyForSync(composed.story.id)
                if local?.coverImageData?.count != composed.story.coverImageData?.count
                    || local?.coverArtGenerationCount != composed.story.coverArtGenerationCount {
                    CoverArtLog.log("sync_applies_cover_change", story: composed.story.id, type: composed.story.storyType,
                                    "iCloud Sync is writing a story whose cover or cover count differs from this phone's copy: cover \(CoverArtLog.describePicture(local?.coverImageData)) -> \(CoverArtLog.describePicture(composed.story.coverImageData)); generation count \(local?.coverArtGenerationCount ?? 0) -> \(composed.story.coverArtGenerationCount ?? 0)")
                }
            }
            appState.applySyncedStory(composed.story)
        }
        for fork in composed.forks where appState.storyForSync(fork.id) != fork {
            appState.applySyncedStory(fork)
        }
        return true
    }

    private func applyAccount(records: [CKRecord], deletions: [(name: String, type: String)]) {
        var usageRaised = false
        for record in records {
            let name = record.recordID.recordName
            state.cache[SyncNames.accountZoneName, default: [:]][name] = SyncCachedRecord(
                hash: SyncCodec.hash(of: record), systemFields: SyncCodec.systemFields(of: record))
            guard record.recordType == SyncNames.RecordType.usage, name.hasPrefix(SyncNames.usagePrefix) else { continue }
            let grantID = String(name.dropFirst(SyncNames.usagePrefix.count))
            let entry = UsageKeychain.Entry(
                storiesUsed: record["storiesUsed"] as? Int ?? 0,
                coversUsed: record["coversUsed"] as? Int ?? 0,
                expires: record["expires"] as? Date ?? .distantPast,
                planID: record["planID"] as? String)
            if UsageKeychain.mergeRemote(id: grantID, entry: entry) { usageRaised = true }
        }
        for (name, _) in deletions { state.cache[SyncNames.accountZoneName]?[name] = nil }
        if usageRaised { NotificationCenter.default.post(name: .usageVaultMerged, object: nil) }
    }

    /// A whole zone was deleted in iCloud (the story was erased on another device, or the reader cleared iCloud data).
    private func zoneWasDeleted(_ zoneID: CKRecordZone.ID) {
        if SyncNames.isAccountZone(zoneID) {
            state.cache[SyncNames.accountZoneName] = nil
            state.zones.remove(SyncNames.accountZoneName)
            return
        }
        guard let id = SyncNames.storyID(of: zoneID) else { return }
        let name = zoneID.zoneName
        state.cache[name] = nil
        state.orphans[name] = nil
        state.zones.remove(name)
        fetchedRecords[id] = nil
        fetchedDeletions[id] = nil
        // Erased on another device: drop our copy if it was already in Recently Deleted. A story still in the
        // library stays, and is uploaded again by the next pass.
        if appState?.recentlyDeleted.contains(where: { $0.id == id }) == true {
            isApplyingRemote = true
            appState?.removeDeletedStoryFromSync(id)
            isApplyingRemote = false
        }
    }

    // MARK: - Results of sending

    private func handleSentDatabaseChanges(_ sent: CKSyncEngine.Event.SentDatabaseChanges) {
        for zone in sent.savedZones { state.zones.insert(zone.zoneID.zoneName) }
        for failure in sent.failedZoneSaves {
            state.zones.remove(failure.zone.zoneID.zoneName)
            report(failure.error)
        }
        scheduleSave()
    }

    private func handleSentRecordChanges(_ sent: CKSyncEngine.Event.SentRecordZoneChanges) {
        for record in sent.savedRecords {
            releaseOutgoingFile(of: record)
            let zone = record.recordID.zoneID.zoneName
            let hash = sentHashes[record.recordID] ?? SyncCodec.hash(of: record)
            sentHashes[record.recordID] = nil
            state.cache[zone, default: [:]][record.recordID.recordName] = SyncCachedRecord(
                hash: hash, systemFields: SyncCodec.systemFields(of: record))
        }
        for id in sent.deletedRecordIDs { state.cache[id.zoneID.zoneName]?[id.recordName] = nil }
        for (id, error) in sent.failedRecordDeletes {
            if error.code == .unknownItem { state.cache[id.zoneID.zoneName]?[id.recordName] = nil } else { report(error) }
        }
        var needsPass = false
        SyncLog.log("sent: saved \(sent.savedRecords.count), deleted \(sent.deletedRecordIDs.count), failed saves \(sent.failedRecordSaves.count), failed deletes \(sent.failedRecordDeletes.count)")
        for failure in sent.failedRecordSaves {
            SyncLog.log("save failed: \(failure.record.recordType) \(failure.record.recordID.recordName.prefix(14)) code \(failure.error.code.rawValue) \(failure.error.code)")
            let id = failure.record.recordID
            sentHashes[id] = nil
            releaseOutgoingFile(of: failure.record)
            switch failure.error.code {
            case .serverRecordChanged:
                // Someone changed the record in iCloud first. Merge their version; if ours is newer it goes again.
                if let server = failure.error.serverRecord { absorb(serverRecord: server) }
                needsPass = true
            case .zoneNotFound:
                state.zones.remove(id.zoneID.zoneName)
                state.cache[id.zoneID.zoneName] = nil
                needsPass = true
            case .unknownItem:
                state.cache[id.zoneID.zoneName]?[id.recordName]?.systemFields = nil
                engine?.state.add(pendingRecordZoneChanges: [.saveRecord(id)])
            case .batchRequestFailed:
                engine?.state.add(pendingRecordZoneChanges: [.saveRecord(id)])
            default:
                report(failure.error)
            }
        }
        scheduleSave()
        if needsPass { reconcileNow() }
    }

    /// The version of a record that iCloud holds, handed back when a save collided with another device's change.
    private func absorb(serverRecord record: CKRecord) {
        keepPicture(of: record)
        let zone = record.recordID.zoneID
        if SyncNames.isAccountZone(zone) {
            applyAccount(records: [record], deletions: [])
        } else if let id = SyncNames.storyID(of: zone) {
            _ = applyStoryChanges(id, records: [record], deletions: [])
        }
    }

    private func report(_ error: CKError) {
        SyncLog.log("error: code \(error.code.rawValue) \(error.code) - \(error.localizedDescription)")
        switch error.code {
        case .quotaExceeded:
            status = .quotaFull
            lastProblem = nil
        case .notAuthenticated:
            status = .noAccount
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy:
            break // the engine retries these itself
        default:
            status = .error(error.localizedDescription)
            #if DEBUG
            print("CloudSync error: \(error)")
            #endif
        }
    }

    // MARK: - Saving the state

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            self?.persistNow()
        }
    }

    private func persistNow() {
        saveTask?.cancel()
        CloudSyncStorage.save(state)
    }
}

// MARK: - Bridge for the engine's callbacks

/// `CKSyncEngine` calls its delegate from any thread; everything it needs happens on the main actor in the manager.
final class CloudSyncDelegate: CKSyncEngineDelegate, @unchecked Sendable {
    weak var manager: CloudSyncManager?

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        await manager?.handle(event, engine: syncEngine)
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        await manager?.nextBatch(context, engine: syncEngine)
    }
}
