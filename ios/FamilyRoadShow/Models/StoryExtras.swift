import Foundation

/// Something added to a story after it was written: today only a podcast transcript is planned, but the type is
/// deliberately generic so other additions (a recap, a character sheet, alternative covers...) need no change to how
/// stories are saved, synced or exported. See the "Extras and story history" section of the iCloud Sync design.
///
/// **Text only.** A podcast is stored as its transcript; no audio is ever saved or synced. Each listener's device
/// reads it aloud in their own chosen voice.
///
/// **Open-ended.** `kind` is a plain string, not an enum, so a build that does not know a kind still keeps the entry
/// untouched (it is saved, synced and exported again as it is). `details` holds anything particular to one kind, as a
/// short piece of JSON text, for the same reason.
///
/// **Placeholders for now.** Every new story starts with one empty podcast and one empty recap (`placeholders(for:)`):
/// `text` is nil until a later release fills them in. They exist so the `WSExtra` record type is created in iCloud
/// (and deployed with the schema) before the features arrive; code that reads an extra must treat `isEmpty` as "not
/// made yet" and show nothing.
struct StoryExtra: Identifiable, Codable, Equatable, Hashable {
    /// The kinds planned so far.
    static let kindPodcast = "podcast"
    static let kindRecap = "recap"
    /// A Silly Story game's Markup Mode export (marked-up story, inputs, model log); see `SillyStoryGame`.
    static let kindMarkup = "markup"

    let id: UUID
    /// What this is, such as "podcast". Unknown kinds are kept as they are.
    var kind: String
    var title: String?
    /// The content as text; for a podcast, the transcript with its speaker labels.
    var text: String?
    /// Who built it, as plain text (a person's id means nothing on another reader's device).
    var creatorName: String?
    /// A stable id for the builder (a CloudKit user id, see `AuthorIdentity`); nil means the story's owner. Not in
    /// `.wander` files; an import sets it to the importing reader.
    var creatorID: String?
    var createdAt: Date
    /// How much of the story it was built from, so a podcast made before the ending can be labeled as such.
    var builtFromPartCount: Int?
    var builtFromPartID: UUID?
    /// Anything particular to this kind, as short JSON text.
    var details: String?

    /// True while nothing has been made yet (a placeholder).
    var isEmpty: Bool { (text ?? "").isEmpty }

    /// The empty podcast and recap every new story starts with. Their ids come from the story's id and the kind, so
    /// they are the same on every device, and they are listed in the order the story is put back together in (by
    /// creation time, then id) so a synced story compares equal to the one on this device.
    static func placeholders(for story: RoadGame) -> [StoryExtra] {
        [kindPodcast, kindRecap]
            .map { kind in
                StoryExtra(id: SyncHash.derivedUUID("extraPlaceholder", story.id.uuidString, kind), kind: kind,
                           createdAt: story.createdAt)
            }
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
    }

    init(
        id: UUID = UUID(),
        kind: String,
        title: String? = nil,
        text: String? = nil,
        creatorName: String? = nil,
        creatorID: String? = nil,
        createdAt: Date = Date(),
        builtFromPartCount: Int? = nil,
        builtFromPartID: UUID? = nil,
        details: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.creatorName = creatorName
        self.creatorID = creatorID
        self.createdAt = createdAt
        self.builtFromPartCount = builtFromPartCount
        self.builtFromPartID = builtFromPartID
        self.details = details
    }
}

/// One line of a story's history: what happened, who did it and when. The history is an audit log only: it never
/// holds the earlier wording of anything that changed. Events are only ever added, never edited, and are removed
/// only when the whole story is erased.
struct StoryEvent: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    /// One of the `StoryEventKind` values, or a kind written by a newer version of the app.
    var kind: String
    var date: Date
    /// Who did it, as plain text; nil means the story's owner.
    var actorName: String?
    /// The CloudKit id of who did it (see `AuthorIdentity`); filled in with the reader's own id when known. Nil means
    /// the story's owner (`Story.authorID`).
    var actorID: String?
    /// The part this concerns, when it concerns one.
    var partID: UUID?
    /// A few words particular to the kind, for example "Part 7" or the new title.
    var detail: String?
    var appVersion: String?

    init(
        id: UUID = UUID(),
        kind: String,
        date: Date = Date(),
        actorName: String? = nil,
        actorID: String? = AuthorIdentity.current,
        partID: UUID? = nil,
        detail: String? = nil,
        appVersion: String? = AppEnvironmentInfo.appVersion
    ) {
        self.id = id
        self.kind = kind
        self.date = date
        self.actorName = actorName
        self.actorID = actorID
        self.partID = partID
        self.detail = detail
        self.appVersion = appVersion
    }
}

/// The kinds of event the app writes today. Plain strings (not an enum) so history written by a newer app still loads.
enum StoryEventKind {
    static let storyStarted = "storyStarted"
    static let historyStarts = "historyStarts"
    static let partAdded = "partAdded"
    static let partChanged = "partChanged"
    static let chapterStarted = "chapterStarted"
    static let chapterRenamed = "chapterRenamed"
    static let titleChanged = "titleChanged"
    static let coverChanged = "coverChanged"
    static let storyFinished = "storyFinished"
    static let storyImported = "storyImported"
    static let storyDeleted = "storyDeleted"
    static let storyRestored = "storyRestored"
    static let storyForked = "storyForked"
    static let extraAdded = "extraAdded"
    static let extraRemoved = "extraRemoved"

    /// A short sentence for the History screen (a later release); also useful in the support audit log.
    static func summary(of event: StoryEvent) -> String {
        let extra = event.detail.map { " (\($0))" } ?? ""
        switch event.kind {
        case storyStarted: return "Story started" + extra
        case historyStarts: return "History starts here"
        case partAdded: return "Part added" + extra
        case partChanged: return "Part changed" + extra
        case chapterStarted: return "Chapter started" + extra
        case chapterRenamed: return "Chapter renamed" + extra
        case titleChanged: return "Title changed" + extra
        case coverChanged: return "Cover changed"
        case storyFinished: return "Story finished"
        case storyImported: return "Story imported"
        case storyDeleted: return "Moved to Recently Deleted"
        case storyRestored: return "Restored from Recently Deleted"
        case storyForked: return "Copy kept" + extra
        case extraAdded: return "Extra added" + extra
        case extraRemoved: return "Extra removed" + extra
        default: return event.kind
        }
    }
}

// MARK: - Recap extras

/// What a per-part "recap" Extra keeps in `StoryExtra.details`, as short JSON text. Kept in `details` (not in new
/// fields) so the recap needs no change to how extras are saved, synced or exported.
struct RecapDetails: Codable, Equatable {
    /// One sentence about just this part, written by OpenAI together with the recap.
    var line: String?
    /// True when the part is the story's ending, whose recap covers the whole story and is written again if the
    /// ending is rewritten. Absent (nil) for every other part.
    var ending: Bool?
}

extension StoryExtra {
    /// The id of the recap Extra for one part. It comes from the part's id, so every device derives the same one and
    /// a part's recap is one record, written once by whoever wrote the part.
    static func recapID(forPart partID: UUID) -> UUID {
        SyncHash.derivedUUID("recap", partID.uuidString)
    }

    /// A recap this short or this long is treated as malformed (the part is still saved, with no recap). The
    /// prompt asks for 60 to 150 words; the range is wide on purpose so a good recap is never thrown away.
    static let usableRecapWordRange = 15...300

    /// The recap text when it is usable (trimmed, and a believable length), else nil.
    static func usableRecap(_ text: String?) -> String? {
        let trimmed = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let words = trimmed.split(whereSeparator: { $0.isWhitespace }).count
        return usableRecapWordRange.contains(words) ? trimmed : nil
    }

    /// The part line when there is one (trimmed and capped), else nil.
    static func usablePartLine(_ text: String?) -> String? {
        let trimmed = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(400))
    }

    /// The recap Extra for one part: the story so far through that part in `text`, the one-sentence part line (and
    /// whether the part is the ending) in `details`.
    static func recap(forPart part: Fragment, partNumber: Int, text: String, line: String?, isEnding: Bool) -> StoryExtra {
        let details = RecapDetails(line: line, ending: isEnding ? true : nil)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = (try? encoder.encode(details)).flatMap { String(data: $0, encoding: .utf8) }
        return StoryExtra(
            id: recapID(forPart: part.id),
            kind: kindRecap,
            text: text,
            creatorID: AuthorIdentity.current,
            createdAt: Date(),
            builtFromPartCount: partNumber,
            builtFromPartID: part.id,
            details: json
        )
    }

    /// What `details` holds for a recap Extra (nil for anything else, or when it cannot be read).
    var recapDetails: RecapDetails? {
        guard kind == StoryExtra.kindRecap, let data = details?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(RecapDetails.self, from: data)
    }

    /// The one-sentence line about this recap's part, if it has one.
    var partLine: String? {
        guard let line = recapDetails?.line?.trimmingCharacters(in: .whitespacesAndNewlines), !line.isEmpty else { return nil }
        return line
    }

    /// True when this recap belongs to the story's ending.
    var isEndingRecap: Bool { recapDetails?.ending == true }
}

extension RoadGame {
    /// The newest part of the story (the last part of the last chapter that has any).
    var newestPart: Fragment? {
        chapters.last(where: { !$0.fragments.isEmpty })?.fragments.last
    }

    /// Every recap that has been written (the empty placeholder every new story starts with is left out).
    var recapExtras: [StoryExtra] {
        (extras ?? []).filter { $0.kind == StoryExtra.kindRecap && !$0.isEmpty }
    }

    /// The recap saved for one part, if any.
    func recapExtra(forPart partID: UUID) -> StoryExtra? {
        recapExtras.first { $0.builtFromPartID == partID }
    }

    /// The recap saved for the newest part, or nil when there is none (an older story, a part whose recap came back
    /// unusable, a synced story whose Extra has not arrived). Everything that shows or reads a recap goes through
    /// this, and shows nothing when it is nil.
    var latestRecap: StoryExtra? {
        guard let part = newestPart else { return nil }
        return recapExtra(forPart: part.id)
    }

    /// True when a recap can be shown or read for the newest part.
    var hasRecap: Bool { latestRecap != nil }

    /// The one-sentence line saved with a part, if any.
    func partLine(forPart partID: UUID) -> String? {
        recapExtra(forPart: partID)?.partLine
    }
}
