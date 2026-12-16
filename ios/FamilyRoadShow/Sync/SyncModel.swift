import Foundation
import CloudKit
import CryptoKit

// MARK: - Names

/// Everything iCloud Sync calls things in CloudKit, in one place.
///
/// Layout (see the "iCloud Sync" design doc): the private database holds one record zone per story, named by the
/// story's id, plus one "account" zone for the plan usage counters. Inside a story's zone:
///
///   story            the story's shared state: title, finished or not, cover choice, synopsis (see StorySplit.swift)
///   setup            what the author chose when starting: theme, tone, hero, setting, AI provider ... written once
///   work             the writer's working data: ideas on screen, OpenAI reply id, cost totals
///   chapter-<id>     one per chapter: title and position
///   part-<id>        one per part: the text, who wrote it, the OpenAI reply id, and the part it follows
///   cover            the cover picture, when the reader made or uploaded one (as an asset)
///   extra-<id>       one per Extra (the podcast placeholder and anything added later)
///   event-<id>       one per history entry (audit log)
///
/// A zone per story is what lets a story be shared with friends later (CloudKit shares work per zone).
enum SyncNames {
    static let containerID = "iCloud.com.three-coves.familyroadshow"
    static let accountZoneName = "account"

    enum RecordType {
        static let story = "RGGame"
        static let setup = "RGSetup"
        static let work = "RGWork"
        static let chapter = "RGChapter"
        static let part = "RGPart"
        static let cover = "RGCover"
        static let extra = "RGExtra"
        static let event = "RGEvent"
        static let usage = "RGUsage"
        static let prefs = "RGPrefs"
    }

    static let storyRecordName = "game"
    static let setupRecordName = "setup"
    static let workRecordName = "work"
    static let coverRecordName = "cover"
    static let prefsRecordName = "prefs"
    static let chapterPrefix = "chapter-"
    static let partPrefix = "part-"
    static let extraPrefix = "extra-"
    static let eventPrefix = "event-"
    static let usagePrefix = "usage-"

    static func storyZoneID(_ id: UUID) -> CKRecordZone.ID {
        CKRecordZone.ID(zoneName: id.uuidString, ownerName: CKCurrentUserDefaultName)
    }

    static let accountZoneID = CKRecordZone.ID(zoneName: accountZoneName, ownerName: CKCurrentUserDefaultName)

    static func isAccountZone(_ zone: CKRecordZone.ID) -> Bool { zone.zoneName == accountZoneName }

    /// The story a zone belongs to; nil for the account zone or a zone this app did not create.
    static func storyID(of zone: CKRecordZone.ID) -> UUID? { UUID(uuidString: zone.zoneName) }

    static func chapterName(_ id: UUID) -> String { chapterPrefix + id.uuidString }
    static func partName(_ id: UUID) -> String { partPrefix + id.uuidString }
    static func extraName(_ id: UUID) -> String { extraPrefix + id.uuidString }
    static func eventName(_ id: UUID) -> String { eventPrefix + id.uuidString }
    static func usageName(_ grantID: String) -> String { usagePrefix + grantID }

    /// The id inside a record name such as "part-<uuid>".
    static func uuid(in recordName: String, prefix: String) -> UUID? {
        guard recordName.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(recordName.dropFirst(prefix.count)))
    }

    /// The record fields that count when two versions of a record are compared. A field a NEWER version of the app
    /// adds is not in this list, so an older app does not see it as a difference (and does not fight over it).
    /// `editedAt` is never compared: it only decides who wins a conflict.
    static let comparedKeys: [String: Set<String>] = [
        RecordType.story: ["title", "updatedAt", "deletedAt", "isComplete", "body"],
        RecordType.setup: ["body"],
        RecordType.work: ["body"],
        RecordType.chapter: ["title", "order"],
        RecordType.part: ["chapterID", "order", "parentID", "text", "authorName", "authorID", "hasBeenChanged", "responseID"],
        RecordType.cover: ["imageHash"],
        RecordType.extra: ["body"],
        RecordType.event: ["body", "date"],
        RecordType.usage: ["storiesUsed", "coversUsed", "expires"],
        RecordType.prefs: ["syncOff"]
    ]
}

// MARK: - Values and drafts

/// One field of a record, in a form that can be compared, hashed, saved to a CKRecord and read back.
enum SyncValue: Equatable {
    case string(String)
    case int(Int)
    case date(Date)
    case data(Data)

    /// A date rounded to the millisecond, which is as exactly as CloudKit keeps one. Every date put in a draft goes
    /// through this, so the value this device hashes is the very value iCloud hands back (otherwise a rounding
    /// difference of one millisecond would look like a change, forever).
    static func moment(_ date: Date) -> SyncValue {
        .date(Date(timeIntervalSince1970: (date.timeIntervalSince1970 * 1000).rounded() / 1000))
    }

    /// A text form used only for hashing. Dates are compared to the millisecond (CloudKit keeps them that exactly).
    var canonical: String {
        switch self {
        case .string(let value): return "s:" + value
        case .int(let value): return "i:\(value)"
        case .date(let value): return "d:\(Int((value.timeIntervalSince1970 * 1000).rounded()))"
        case .data(let value): return "b:" + SyncHash.hex(of: value)
        }
    }
}

enum SyncHash {
    static func hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// A fingerprint of a record's content: which record type, and the compared fields in a fixed order.
    static func hash(type: String, fields: [String: SyncValue]) -> String {
        let keys = SyncNames.comparedKeys[type] ?? []
        var hasher = SHA256()
        hasher.update(data: Data((type + "\n").utf8))
        for key in fields.keys.sorted() where keys.contains(key) {
            if let value = fields[key] {
                hasher.update(data: Data("\(key)=\(value.canonical)\n".utf8))
            }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// A UUID worked out from other ids, so two devices that meet the same situation make the same new id.
    static func derivedUUID(_ parts: String...) -> UUID {
        var hasher = SHA256()
        for part in parts { hasher.update(data: Data((part + "|").utf8)) }
        let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        let chars = Array(hex)
        func slice(_ from: Int, _ to: Int) -> String { String(chars[from..<to]) }
        // Version 5 / variant bits, so the result is a well-formed UUID.
        let time3 = "5" + slice(13, 16)
        let variantNibble = ["8", "9", "a", "b"][Int(String(chars[16]), radix: 16)! % 4]
        let clock = variantNibble + slice(17, 20)
        return UUID(uuidString: "\(slice(0, 8))-\(slice(8, 12))-\(time3)-\(clock)-\(slice(20, 32))") ?? UUID()
    }
}

/// A record as this device wants it to be in iCloud: its name, type, fields and (for a cover) the picture bytes.
struct SyncDraft {
    let recordName: String
    let recordType: String
    let fields: [String: SyncValue]
    /// The picture for a cover record; saved as a CloudKit asset, never part of `fields`.
    let assetData: Data?
    let hash: String

    init(recordName: String, recordType: String, fields: [String: SyncValue], assetData: Data? = nil) {
        self.recordName = recordName
        self.recordType = recordType
        self.fields = fields
        self.assetData = assetData
        self.hash = SyncHash.hash(type: recordType, fields: fields)
    }
}

// MARK: - CKRecord conversion

enum SyncCodec {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
    static let decoder = JSONDecoder()

    /// Every field of a record that this app understands as a plain value (assets are left out; a cover's picture is
    /// identified by its `imageHash` field instead).
    static func fields(of record: CKRecord) -> [String: SyncValue] {
        var out: [String: SyncValue] = [:]
        for key in record.allKeys() {
            let value = record[key]
            if let text = value as? String {
                out[key] = .string(text)
            } else if let date = value as? Date {
                out[key] = .date(date)
            } else if let data = value as? Data {
                out[key] = .data(data)
            } else if let number = value as? Int {
                out[key] = .int(number)
            }
        }
        return out
    }

    static func hash(of record: CKRecord) -> String {
        SyncHash.hash(type: record.recordType, fields: fields(of: record))
    }

    /// Puts a draft's values on a record. Fields the draft does not have are cleared.
    static func fill(_ record: CKRecord, from draft: SyncDraft, assetURL: URL?) {
        for key in record.allKeys() where draft.fields[key] == nil && key != "image" {
            record[key] = nil
        }
        for (key, value) in draft.fields {
            switch value {
            case .string(let text): record[key] = text as CKRecordValue
            case .int(let number): record[key] = number as CKRecordValue
            case .date(let date): record[key] = date as CKRecordValue
            case .data(let data): record[key] = data as CKRecordValue
            }
        }
        if let assetURL {
            record["image"] = CKAsset(fileURL: assetURL)
        } else if draft.recordType == SyncNames.RecordType.cover {
            record["image"] = nil
        }
    }

    /// The part of a record CloudKit needs to update it later (its change tag), as bytes.
    static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    static func record(fromSystemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        return CKRecord(coder: coder)
    }

    static func encode<T: Encodable>(_ value: T) -> Data? { try? encoder.encode(value) }
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? { try? decoder.decode(type, from: data) }
}

// MARK: - A story taken apart

struct SyncChapter: Codable, Equatable {
    var id: UUID
    var title: String
    var order: Int
    var editedAt: Date
}

struct SyncPart: Codable, Equatable {
    var id: UUID
    var chapterID: UUID
    /// Position inside the chapter.
    var order: Int
    /// The part this one follows (the previous part of the story). Two parts that follow the same part are a fork.
    var parentID: UUID?
    var text: String
    var authorName: String?
    /// The writer's CloudKit id (see `AuthorIdentity`); nil until known.
    var authorID: String?
    var hasBeenChanged: Bool
    var responseID: String?
    var editedAt: Date
}

/// A story split into the pieces that are saved as separate records. This is the form sync works in: a local story is
/// taken apart (`init(story:)`), records from iCloud are merged into it, and it is put back together (`compose()`).
struct StoryParts {
    /// The story without its chapters, cover picture, extras and history.
    var header: RoadGame
    var chapters: [UUID: SyncChapter] = [:]
    var parts: [UUID: SyncPart] = [:]
    var cover: Data?
    var coverEditedAt: Date
    var extras: [UUID: StoryExtra] = [:]
    var events: [UUID: StoryEvent] = [:]

    var storyID: UUID { header.id }

    init(header: RoadGame) {
        var stripped = header
        stripped.chapters = []
        stripped.coverImageData = nil
        stripped.extras = nil
        stripped.history = nil
        self.header = stripped
        self.coverEditedAt = header.updatedAt
    }

    /// Takes a story apart. `editedAt` on each piece is the story's `updatedAt`: the moment of its last change, which
    /// is what decides who wins when two devices changed the same piece.
    init(story: RoadGame) {
        self.init(header: story)
        let editedAt = story.updatedAt
        var previous: UUID?
        for (chapterIndex, chapter) in story.chapters.enumerated() {
            chapters[chapter.id] = SyncChapter(id: chapter.id, title: chapter.title, order: chapterIndex, editedAt: editedAt)
            for (index, fragment) in chapter.fragments.enumerated() {
                parts[fragment.id] = SyncPart(
                    id: fragment.id, chapterID: chapter.id, order: index, parentID: previous, text: fragment.text,
                    authorName: fragment.authorName, authorID: fragment.authorID, hasBeenChanged: fragment.hasBeenChanged,
                    responseID: fragment.responseID, editedAt: editedAt)
                previous = fragment.id
            }
        }
        cover = story.coverImageData
        for extra in story.extras ?? [] { extras[extra.id] = extra }
        for event in story.history ?? [] { events[event.id] = event }
    }

    // MARK: Drafts

    /// The story record: what every reader should see the same (see StorySplit.swift). `title`, `updatedAt`,
    /// `deletedAt` and `isComplete` are also kept as plain fields so they can be read in the CloudKit Console.
    static func draft(state header: RoadGame) -> SyncDraft {
        let state = StoryState(of: header)
        var fields: [String: SyncValue] = [
            "title": .string(state.title),
            "updatedAt": SyncValue.moment(state.updatedAt),
            "isComplete": .int(state.isComplete ? 1 : 0)
        ]
        if let data = SyncCodec.encode(state) { fields["body"] = .data(data) }
        if let deleted = state.deletedAt { fields["deletedAt"] = SyncValue.moment(deleted) }
        return SyncDraft(recordName: SyncNames.storyRecordName, recordType: SyncNames.RecordType.story, fields: fields)
    }

    /// The setup record: what the author chose when starting. The plain fields are for reading in the Console; the
    /// full setup is `body`. `editedAt` only decides who wins if two devices changed the setup at once.
    static func draft(setup header: RoadGame) -> SyncDraft {
        let setup = StorySetup(of: header)
        var fields: [String: SyncValue] = [
            "theme": .string(header.theme.rawValue),
            "tone": .string(header.tone.rawValue),
            "heroName": .string(header.heroName),
            "setting": .string(header.setting),
            "createdAt": SyncValue.moment(header.createdAt),
            "editedAt": SyncValue.moment(header.updatedAt)
        ]
        if let type = header.storyType { fields["storyType"] = .string(type.rawValue) }
        if let authorID = header.authorID, !authorID.isEmpty { fields["authorID"] = .string(authorID) }
        if let data = SyncCodec.encode(setup) { fields["body"] = .data(data) }
        return SyncDraft(recordName: SyncNames.setupRecordName, recordType: SyncNames.RecordType.setup, fields: fields)
    }

    /// The work record: the writer's ideas on screen, the OpenAI reply id and the cost totals.
    static func draft(work header: RoadGame) -> SyncDraft {
        var fields: [String: SyncValue] = ["editedAt": SyncValue.moment(header.updatedAt)]
        if let data = SyncCodec.encode(StoryWork(of: header)) { fields["body"] = .data(data) }
        return SyncDraft(recordName: SyncNames.workRecordName, recordType: SyncNames.RecordType.work, fields: fields)
    }

    static func draft(_ chapter: SyncChapter) -> SyncDraft {
        SyncDraft(recordName: SyncNames.chapterName(chapter.id), recordType: SyncNames.RecordType.chapter, fields: [
            "title": .string(chapter.title),
            "order": .int(chapter.order),
            "editedAt": SyncValue.moment(chapter.editedAt)
        ])
    }

    static func draft(_ part: SyncPart) -> SyncDraft {
        var fields: [String: SyncValue] = [
            "chapterID": .string(part.chapterID.uuidString),
            "order": .int(part.order),
            "text": .string(part.text),
            "hasBeenChanged": .int(part.hasBeenChanged ? 1 : 0),
            "editedAt": SyncValue.moment(part.editedAt)
        ]
        if let parent = part.parentID { fields["parentID"] = .string(parent.uuidString) }
        if let author = part.authorName { fields["authorName"] = .string(author) }
        if let authorID = part.authorID, !authorID.isEmpty { fields["authorID"] = .string(authorID) }
        if let response = part.responseID, !response.isEmpty { fields["responseID"] = .string(response) }
        return SyncDraft(recordName: SyncNames.partName(part.id), recordType: SyncNames.RecordType.part, fields: fields)
    }

    static func draft(cover: Data, editedAt: Date) -> SyncDraft {
        SyncDraft(recordName: SyncNames.coverRecordName, recordType: SyncNames.RecordType.cover, fields: [
            "imageHash": .string(SyncHash.hex(of: cover)),
            "editedAt": SyncValue.moment(editedAt)
        ], assetData: cover)
    }

    static func draft(_ extra: StoryExtra) -> SyncDraft? {
        guard let body = SyncCodec.encode(extra) else { return nil }
        return SyncDraft(recordName: SyncNames.extraName(extra.id), recordType: SyncNames.RecordType.extra, fields: [
            "body": .data(body),
            "editedAt": SyncValue.moment(extra.createdAt)
        ])
    }

    static func draft(_ event: StoryEvent) -> SyncDraft? {
        guard let body = SyncCodec.encode(event) else { return nil }
        return SyncDraft(recordName: SyncNames.eventName(event.id), recordType: SyncNames.RecordType.event, fields: [
            "body": .data(body),
            "date": SyncValue.moment(event.date)
        ])
    }

    /// Every record this story should have in iCloud, by record name.
    func drafts() -> [String: SyncDraft] {
        var out: [String: SyncDraft] = [:]
        for head in [Self.draft(state: header), Self.draft(setup: header), Self.draft(work: header)] {
            out[head.recordName] = head
        }
        for chapter in chapters.values { let d = Self.draft(chapter); out[d.recordName] = d }
        for part in parts.values { let d = Self.draft(part); out[d.recordName] = d }
        if let cover { let d = Self.draft(cover: cover, editedAt: coverEditedAt); out[d.recordName] = d }
        for extra in extras.values { if let d = Self.draft(extra) { out[d.recordName] = d } }
        for event in events.values { if let d = Self.draft(event) { out[d.recordName] = d } }
        return out
    }

    /// A story that is new on this device, built from the records that arrived for it. nil while the records it
    /// cannot do without (its state and its setup) have not both arrived.
    static func bootstrap(from records: [CKRecord]) -> StoryParts? {
        guard let storyRecord = records.first(where: { $0.recordType == SyncNames.RecordType.story }) else { return nil }
        guard let stateData = storyRecord["body"] as? Data, let state = SyncCodec.decode(StoryState.self, from: stateData),
              let setupRecord = records.first(where: { $0.recordType == SyncNames.RecordType.setup }),
              let setupData = setupRecord["body"] as? Data, let setup = SyncCodec.decode(StorySetup.self, from: setupData),
              let id = SyncNames.storyID(of: storyRecord.recordID.zoneID) else { return nil }
        var story = RoadGame(id: id, title: state.title, theme: setup.theme, tone: setup.tone,
                          heroName: setup.heroName, setting: setup.setting, chapters: [])
        setup.apply(to: &story)
        state.apply(to: &story)
        if let workRecord = records.first(where: { $0.recordType == SyncNames.RecordType.work }),
           let workData = workRecord["body"] as? Data, let work = SyncCodec.decode(StoryWork.self, from: workData) {
            work.apply(to: &story)
        }
        return StoryParts(header: story)
    }

    // MARK: Putting it back together

    struct Composed {
        /// The story as it reads now.
        var story: RoadGame
        /// Copies kept when two devices continued the same story at once (each is a complete story of its own).
        var forks: [RoadGame]
        /// Parts that cannot be placed yet because the part they follow, or their chapter, has not arrived.
        var orphans: [SyncPart]
    }

    func compose() -> Composed {
        // A part can be placed when its chapter is known and the part it follows can be placed.
        var childrenOf: [UUID: [SyncPart]] = [:]
        var roots: [SyncPart] = []
        for part in parts.values where chapters[part.chapterID] != nil {
            if let parent = part.parentID {
                childrenOf[parent, default: []].append(part)
            } else {
                roots.append(part)
            }
        }
        var placed: [UUID: SyncPart] = [:]
        var queue = roots
        while let next = queue.popLast() {
            if placed[next.id] != nil { continue }
            placed[next.id] = next
            queue.append(contentsOf: childrenOf[next.id] ?? [])
        }
        let orphans = parts.values.filter { placed[$0.id] == nil }.sorted { $0.id.uuidString < $1.id.uuidString }

        // Tips: placed parts that no other placed part follows. One tip is a normal story; more is a fork.
        let followed = Set(placed.values.compactMap(\.parentID))
        let tips = placed.values.filter { !followed.contains($0.id) }.sorted {
            ($0.editedAt, $0.id.uuidString) > ($1.editedAt, $1.id.uuidString)
        }

        func chain(to tip: SyncPart) -> [SyncPart] {
            var out = [tip]
            var current = tip
            var steps = 0
            while let parentID = current.parentID, let parent = placed[parentID], steps < 100_000 {
                out.append(parent)
                current = parent
                steps += 1
            }
            return out.reversed()
        }

        guard let winner = tips.first else {
            return Composed(story: build(chain: []), forks: [], orphans: orphans)
        }
        let mainStory = build(chain: chain(to: winner))
        var forks: [RoadGame] = []
        for loser in tips.dropFirst() {
            forks.append(forkStory(chain: chain(to: loser), tip: loser))
        }
        return Composed(story: mainStory, forks: forks, orphans: orphans)
    }

    /// Builds the story for one line of parts (root to tip).
    private func build(chain: [SyncPart]) -> RoadGame {
        var story = header
        let used = Set(chain.map(\.chapterID))
        let anyPartChapters = Set(parts.values.map(\.chapterID))
        let chapterList = chapters.values
            .filter { used.contains($0.id) || !anyPartChapters.contains($0.id) }
            .sorted { ($0.order, $0.id.uuidString) < ($1.order, $1.id.uuidString) }
        let byChapter = Dictionary(grouping: chain, by: \.chapterID)
        story.chapters = chapterList.map { chapter in
            Chapter(id: chapter.id, title: chapter.title, fragments: (byChapter[chapter.id] ?? []).map { part in
                Fragment(id: part.id, text: part.text, authorName: part.authorName,
                         hasBeenChanged: part.hasBeenChanged, responseID: part.responseID, authorID: part.authorID)
            })
        }
        story.coverImageData = cover
        story.extras = extras.isEmpty ? nil : extras.values.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        story.history = events.isEmpty ? nil : events.values.sorted { ($0.date, $0.id.uuidString) < ($1.date, $1.id.uuidString) }
        return story
    }

    /// The copy kept for the line that lost: its own story with a name that says where it came from. Every field is
    /// worked out from the data (never from the clock or a random id), so every device that sees the same fork makes
    /// the very same copy and the copies merge instead of piling up.
    private func forkStory(chain: [SyncPart], tip: SyncPart) -> RoadGame {
        var story = build(chain: chain)
        story.id = SyncHash.derivedUUID("fork", header.id.uuidString, tip.id.uuidString)
        story.title = String(header.title.prefix(RoadGame.maxTitleLength - 15)) + " (other device)"
        story.updatedAt = tip.editedAt
        story.extras = nil
        story.deletedAt = nil
        var history = story.history ?? []
        let eventID = SyncHash.derivedUUID("forkEvent", header.id.uuidString, tip.id.uuidString)
        history.append(StoryEvent(id: eventID, kind: StoryEventKind.storyForked, date: tip.editedAt,
                                  detail: "kept when two devices continued the story", appVersion: nil))
        story.history = history
        return story
    }
}

// MARK: - Merging records from iCloud into a story

/// What happened to one record when it was merged.
enum SyncMergeOutcome {
    /// Local already had the same content.
    case same
    /// The iCloud version replaced (or added to) the local one.
    case appliedRemote
    /// Both sides changed it; this device's version is newer and stays (and will be uploaded).
    case keptLocal
}

enum SyncMerge {
    /// Who wins when both sides changed a record since they last agreed.
    private static func decide(localHash: String?, cachedHash: String?, remoteHash: String,
                               localEdited: Date, remoteEdited: Date) -> SyncMergeOutcome {
        guard let localHash else { return .appliedRemote }
        if localHash == remoteHash { return .same }
        if cachedHash == localHash { return .appliedRemote } // this device has not changed it since they last agreed
        return remoteEdited >= localEdited ? .appliedRemote : .keptLocal
    }

    /// Merges one record from iCloud into `parts`. `cachedHash` is what this device last saw in iCloud for the
    /// record (nil if it never has).
    @discardableResult
    static func merge(_ record: CKRecord, into parts: inout StoryParts, cachedHash: String?) -> SyncMergeOutcome? {
        let name = record.recordID.recordName
        let remoteHash = SyncCodec.hash(of: record)

        switch record.recordType {
        case SyncNames.RecordType.story:
            guard let data = record["body"] as? Data, let remote = SyncCodec.decode(StoryState.self, from: data) else { return nil }
            let local = StoryState(of: parts.header)
            let localHash = StoryParts.draft(state: parts.header).hash
            if localHash == remoteHash { return .same }
            if cachedHash == localHash {
                remote.apply(to: &parts.header)
                return .appliedRemote
            }
            // Both changed.
            let merged = StoryState.merged(local: local, remote: remote)
            merged.state.apply(to: &parts.header)
            return merged.remoteIsNewer ? .appliedRemote : .keptLocal

        case SyncNames.RecordType.setup:
            // The setup is written once by the author and is not touched by ordinary turns, so a difference here
            // is rare; when both devices did change it, the newer edit wins.
            guard let data = record["body"] as? Data, let remote = SyncCodec.decode(StorySetup.self, from: data) else { return nil }
            let localHash = StoryParts.draft(setup: parts.header).hash
            if localHash == remoteHash { return .same }
            let remoteEdited = record["editedAt"] as? Date ?? .distantPast
            if cachedHash == localHash || remoteEdited >= parts.header.updatedAt {
                remote.apply(to: &parts.header)
                return .appliedRemote
            }
            return .keptLocal

        case SyncNames.RecordType.work:
            guard let data = record["body"] as? Data, let remote = SyncCodec.decode(StoryWork.self, from: data) else { return nil }
            let local = StoryWork(of: parts.header)
            let localHash = StoryParts.draft(work: parts.header).hash
            if localHash == remoteHash { return .same }
            if cachedHash == localHash {
                remote.apply(to: &parts.header)
                return .appliedRemote
            }
            let remoteEdited = record["editedAt"] as? Date ?? .distantPast
            let remoteIsNewer = remoteEdited >= parts.header.updatedAt
            StoryWork.merged(local: local, remote: remote, remoteIsNewer: remoteIsNewer).apply(to: &parts.header)
            return remoteIsNewer ? .appliedRemote : .keptLocal

        case SyncNames.RecordType.chapter:
            guard let id = SyncNames.uuid(in: name, prefix: SyncNames.chapterPrefix),
                  let title = record["title"] as? String else { return nil }
            let remote = SyncChapter(id: id, title: title, order: record["order"] as? Int ?? 0,
                                     editedAt: record["editedAt"] as? Date ?? .distantPast)
            let local = parts.chapters[id]
            let outcome = decide(localHash: local.map { StoryParts.draft($0).hash }, cachedHash: cachedHash,
                                 remoteHash: remoteHash, localEdited: local?.editedAt ?? .distantPast, remoteEdited: remote.editedAt)
            if outcome == .appliedRemote { parts.chapters[id] = remote }
            return outcome

        case SyncNames.RecordType.part:
            guard let id = SyncNames.uuid(in: name, prefix: SyncNames.partPrefix),
                  let chapterText = record["chapterID"] as? String, let chapterID = UUID(uuidString: chapterText),
                  let text = record["text"] as? String else { return nil }
            let remote = SyncPart(
                id: id, chapterID: chapterID, order: record["order"] as? Int ?? 0,
                parentID: (record["parentID"] as? String).flatMap { UUID(uuidString: $0) },
                text: text, authorName: record["authorName"] as? String,
                authorID: record["authorID"] as? String,
                hasBeenChanged: (record["hasBeenChanged"] as? Int ?? 0) != 0,
                responseID: record["responseID"] as? String,
                editedAt: record["editedAt"] as? Date ?? .distantPast)
            let local = parts.parts[id]
            let outcome = decide(localHash: local.map { StoryParts.draft($0).hash }, cachedHash: cachedHash,
                                 remoteHash: remoteHash, localEdited: local?.editedAt ?? .distantPast, remoteEdited: remote.editedAt)
            if outcome == .appliedRemote { parts.parts[id] = remote }
            return outcome

        case SyncNames.RecordType.cover:
            guard let asset = record["image"] as? CKAsset, let url = asset.fileURL, let data = try? Data(contentsOf: url) else { return nil }
            let edited = record["editedAt"] as? Date ?? .distantPast
            let localHash = parts.cover.map { StoryParts.draft(cover: $0, editedAt: parts.coverEditedAt).hash }
            let outcome = decide(localHash: localHash, cachedHash: cachedHash, remoteHash: remoteHash,
                                 localEdited: parts.coverEditedAt, remoteEdited: edited)
            if outcome == .appliedRemote {
                parts.cover = data
                parts.coverEditedAt = edited
            }
            return outcome

        case SyncNames.RecordType.extra:
            guard let id = SyncNames.uuid(in: name, prefix: SyncNames.extraPrefix),
                  let body = record["body"] as? Data, let remote = SyncCodec.decode(StoryExtra.self, from: body) else { return nil }
            let local = parts.extras[id]
            let outcome = decide(localHash: local.flatMap { StoryParts.draft($0)?.hash }, cachedHash: cachedHash,
                                 remoteHash: remoteHash, localEdited: local?.createdAt ?? .distantPast, remoteEdited: remote.createdAt)
            if outcome == .appliedRemote { parts.extras[id] = remote }
            return outcome

        case SyncNames.RecordType.event:
            guard let id = SyncNames.uuid(in: name, prefix: SyncNames.eventPrefix),
                  let body = record["body"] as? Data, let remote = SyncCodec.decode(StoryEvent.self, from: body) else { return nil }
            if parts.events[id] != nil { return .same }
            parts.events[id] = remote
            return .appliedRemote

        default:
            return nil // a record type from a newer version of the app
        }
    }

    /// Applies a record another device deleted. A piece this device changed since is kept (it will be uploaded again).
    static func remove(recordName name: String, recordType: String, from parts: inout StoryParts, cachedHash: String?) {
        switch recordType {
        case SyncNames.RecordType.chapter:
            guard let id = SyncNames.uuid(in: name, prefix: SyncNames.chapterPrefix), let local = parts.chapters[id] else { return }
            if StoryParts.draft(local).hash == cachedHash { parts.chapters[id] = nil }
        case SyncNames.RecordType.part:
            guard let id = SyncNames.uuid(in: name, prefix: SyncNames.partPrefix), let local = parts.parts[id] else { return }
            if StoryParts.draft(local).hash == cachedHash { parts.parts[id] = nil }
        case SyncNames.RecordType.cover:
            guard let cover = parts.cover else { return }
            if StoryParts.draft(cover: cover, editedAt: parts.coverEditedAt).hash == cachedHash { parts.cover = nil }
        case SyncNames.RecordType.extra:
            guard let id = SyncNames.uuid(in: name, prefix: SyncNames.extraPrefix), let local = parts.extras[id] else { return }
            if StoryParts.draft(local)?.hash == cachedHash { parts.extras[id] = nil }
        default:
            break // the story, setup and work records and the history are only ever removed with the whole story
        }
    }
}
