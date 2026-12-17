import Foundation

/// Something saved with a game besides its text, such as a Silly Story's Markup Mode export. `kind` is a plain string
/// so new kinds need no change to how games are saved or synced. `details` holds anything particular to one kind, as
/// short JSON text.
struct StoryExtra: Identifiable, Codable, Equatable, Hashable {
    /// The kinds in use.
    /// A Silly Story game's Markup Mode export (marked-up story, inputs, model log); see `SillyStoryGame`.
    static let kindMarkup = "markup"

    let id: UUID
    /// What this is, such as "markup". Unknown kinds are kept as they are.
    var kind: String
    var title: String?
    /// The content as text.
    var text: String?
    /// Who built it, as plain text (a person's id means nothing on another reader's device).
    var creatorName: String?
    /// A stable id for the builder (a CloudKit user id, see `AuthorIdentity`); nil means the story's owner. Not in
    /// `.wander` files; an import sets it to the importing reader.
    var creatorID: String?
    var createdAt: Date
    /// How much of the game it was built from.
    var builtFromPartCount: Int?
    var builtFromPartID: UUID?
    /// Anything particular to this kind, as short JSON text.
    var details: String?

    /// True while it has no text.
    var isEmpty: Bool { (text ?? "").isEmpty }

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
