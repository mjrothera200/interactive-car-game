import Foundation

/// Works out which history entries (the story's audit log) a change to a story deserves, by comparing the story as it
/// was before the change with the story after it. Done in one place (`AppState.finishUpdate`) so that no call site that
/// edits a story has to remember to write its own log entry.
///
/// The log records WHAT happened, never the old wording: a changed part is logged as "Part 4 changed" only. Edits made
/// by hand and edits made with the AI both appear as "changed" (telling them apart is a later refinement).
enum StoryHistory {
    static func events(from before: RoadGame, to after: RoadGame, now: Date = Date()) -> [StoryEvent] {
        var events: [StoryEvent] = []

        if before.title != after.title {
            events.append(StoryEvent(kind: StoryEventKind.titleChanged, date: now, detail: after.title))
        }

        // Chapters and parts.
        let oldChapters = Dictionary(before.chapters.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var oldParts: [UUID: Fragment] = [:]
        for chapter in before.chapters { for part in chapter.fragments { oldParts[part.id] = part } }

        var partNumber = 0
        for chapter in after.chapters {
            if let old = oldChapters[chapter.id] {
                if old.title != chapter.title {
                    events.append(StoryEvent(kind: StoryEventKind.chapterRenamed, date: now, detail: chapter.title))
                }
            } else {
                events.append(StoryEvent(kind: StoryEventKind.chapterStarted, date: now, detail: chapter.title))
            }
            for part in chapter.fragments {
                partNumber += 1
                if let old = oldParts[part.id] {
                    if old.text != part.text {
                        events.append(StoryEvent(kind: StoryEventKind.partChanged, date: now, partID: part.id, detail: "Part \(partNumber)"))
                    }
                } else {
                    events.append(StoryEvent(kind: StoryEventKind.partAdded, date: now, partID: part.id, detail: "Part \(partNumber)"))
                }
            }
        }

        if before.coverImageData != after.coverImageData
            || before.coverImageName != after.coverImageName
            || before.coverPalette != after.coverPalette {
            events.append(StoryEvent(kind: StoryEventKind.coverChanged, date: now))
        }

        if !before.isComplete && after.isComplete {
            events.append(StoryEvent(kind: StoryEventKind.storyFinished, date: now))
        }

        // Extras (the podcast placeholder and anything added later).
        let oldExtraIDs = Set((before.extras ?? []).map(\.id))
        let newExtraIDs = Set((after.extras ?? []).map(\.id))
        // A recap is saved with every part and is not worth its own line: the part's own "Part added" line covers it.
        for extra in after.extras ?? [] where !oldExtraIDs.contains(extra.id) && extra.kind != StoryExtra.kindRecap {
            events.append(StoryEvent(kind: StoryEventKind.extraAdded, date: now, detail: extra.kind))
        }
        for extra in before.extras ?? [] where !newExtraIDs.contains(extra.id) && extra.kind != StoryExtra.kindRecap {
            events.append(StoryEvent(kind: StoryEventKind.extraRemoved, date: now, detail: extra.kind))
        }

        return events
    }
}
