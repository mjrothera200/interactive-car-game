import Foundation
import UIKit

/// What the CarPlay screens show and how they describe it. Pure data and wording, no CarPlay types, so the rules (which
/// stories, in which order, how many, what each row says) can be read and tested apart from the templates.
///
/// Limits from Apple's CarPlay guide for audio apps: some cars show only 12 list items, so every list here is at most 12.
@MainActor
enum CarPlayLibrary {
    /// The most rows any CarPlay list shows.
    static let maximumRows = 12

    /// The stories CarPlay can play: the reader's own (solo) stories, newest change first. "Wandering Together" stories are
    /// hidden in the app, so they are left out here too.
    static func stories() -> [RoadGame] {
        let all = SharedApp.appState.soloStories
            .filter { !$0.chapters.isEmpty }
            .sorted { $0.updatedAt > $1.updatedAt }
        return Array(all.prefix(maximumRows))
    }

    /// The stories the Continue tab offers: every story still in progress (not finished, with something written), newest
    /// change first, at most 12. Wherever it was started (the phone's reading screen, Audio Mode, the car) it is here.
    static func activeStories() -> [RoadGame] {
        activeStories(from: SharedApp.appState.soloStories)
    }

    static func activeStories(from stories: [RoadGame]) -> [RoadGame] {
        let active = stories
            .filter { !$0.isComplete && !$0.chapters.isEmpty }
            .sorted { $0.updatedAt > $1.updatedAt }
        return Array(active.prefix(maximumRows))
    }

    /// "3 parts" / "1 part", with "Finished" in front for a story that is complete.
    static func summary(of story: RoadGame) -> String {
        let count = story.fragmentCount
        let parts = "\(count) \(count == 1 ? "part" : "parts")"
        return story.isComplete ? "Finished, \(parts)" : parts
    }

    /// The label of a chapter row: its number and title ("1. Matt is Drawn In"), or "Chapter N" when the title is empty.
    static func chapterTitle(_ chapter: Chapter, at index: Int) -> String {
        let title = chapter.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? "Chapter \(index + 1)" : "\(index + 1). \(title)"
    }

    /// The chapter rows for the story's own list, at most `maximumRows - 1` (the first row is always "Continue" or "Play the
    /// whole story"). A story with more chapters than fit shows "Start from the beginning" and then its most recent chapters.
    /// Each entry is (index into `story.chapters`, label, detail), always in ascending chapter order; the "Start from the beginning" row, when there is one, has index 0.
    static func chapterRows(of story: RoadGame) -> [(index: Int, label: String, detail: String)] {
        let room = maximumRows - 1
        let indices = Array(story.chapters.indices).sorted()
        var rows: [(index: Int, label: String, detail: String)] = []
        let shown: [Int]
        if indices.count <= room {
            shown = indices
        } else {
            rows.append((index: 0, label: "Start from the beginning", detail: chapterTitle(story.chapters[0], at: 0)))
            shown = Array(indices.suffix(room - 1)).sorted()
        }
        for index in shown {
            let chapter = story.chapters[index]
            let count = chapter.fragments.count
            rows.append((index: index, label: chapterTitle(chapter, at: index), detail: "\(count) \(count == 1 ? "part" : "parts")"))
        }
        return rows
    }

    /// The story's cover as a small square image for a list row, or nil when it has none the app can draw cheaply.
    static func listImage(for story: RoadGame, side: CGFloat = 90) -> UIImage? {
        guard let image = NowPlayingArtwork.image(for: story, surface: "carplay-list") else { return nil }
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 2
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let scale = max(side / image.size.width, side / image.size.height)
            let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height))
        }
    }
}
