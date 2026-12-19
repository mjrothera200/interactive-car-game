import Foundation

/// Turns a finished round of Silly Story into a saved `RoadGame`: the clean story (one part holding every paragraph:
/// a Silly Story is short enough to read on one page), the trip, the players and the template, plus the Markup Mode export (marked-up story, every input and the
/// on-device model log) as a "markup" Extra, so any saved game can be checked later.
enum SillyStoryGame {
    /// The words a player can type for one slot: trimmed, single-spaced, no braces (they mark placeholders), at most
    /// `maxWordLength` characters.
    static let maxWordLength = 40

    static func cleanedWord(_ raw: String) -> String {
        let noBraces = raw.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
        let singleSpaced = noBraces.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(singleSpaced.prefix(maxWordLength)).trimmedText
    }

    /// The finished story as plain text, paragraphs separated by a blank line.
    static func storyText(_ rendering: SillyStoryRenderer.Rendering) -> String {
        rendering.paragraphs.map { $0.map(\.text).joined() }.filter { !$0.trimmedText.isEmpty }.joined(separator: "\n\n")
    }

    /// The saved game for a finished round. `title` is this round's own title (`GameTitleService`); without one
    /// the template's title is used.
    static func makeGame(template: SillyStoryTemplate, trip: Trip?, players: [Player], casting: [String: Player?],
                         rendering: SillyStoryRenderer.Rendering, markupExport: String, title: String? = nil) -> RoadGame {
        let title = title ?? template.title
        let text = storyText(rendering)
        let author = AuthorIdentity.current
        let leadKey = template.cast.first?.key ?? ""
        let lead = (casting[leadKey] ?? nil)?.displayName ?? template.cast.first?.fallback ?? ""
        var game = RoadGame(
            title: title,
            theme: theme(for: template.category),
            tone: .humorous,
            heroName: lead,
            setting: trip?.to.trimmedText ?? "",
            chapters: [Chapter(title: title, fragments: [Fragment(text: text, authorID: author)])],
            coverPalette: CoverPalette.allCases.randomElement() ?? .duskBlue,
            isComplete: true
        )
        game.gameType = .sillyStory
        game.tripID = trip?.id
        game.playerIDs = players.map(\.id)
        game.templateID = template.id
        game.cast = castList(template: template, casting: casting)
        game.authorID = author
        game.history = [StoryEvent(kind: StoryEventKind.storyStarted)]
        let markup = StoryExtra(kind: StoryExtra.kindMarkup, title: "Markup", text: markupExport, createdAt: game.createdAt)
        game.extras = [markup]
            .sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        return game
    }

    /// The cast for a custom cover (`CustomCoverArtMaker`): each part with its player, or its stand-in.
    static func coverCast(template: SillyStoryTemplate, casting: [String: Player?]) -> [CoverCastMember] {
        template.cast.map { member in
            let player = casting[member.key] ?? nil
            return CoverCastMember(name: player?.displayName ?? member.fallback, part: member.part, player: player)
        }
    }

    /// The cast in template order: each part with the player who took it, or its stand-in.
    static func castList(template: SillyStoryTemplate, casting: [String: Player?]) -> [GameCastMember] {
        template.cast.map { member in
            if let player = casting[member.key] ?? nil {
                return GameCastMember(name: player.displayName, part: member.part, isPlayer: true)
            }
            return GameCastMember(name: member.fallback, part: member.part, isPlayer: false)
        }
    }

    /// The nearest of the old story themes, still used for the narration music and cover colors.
    private static func theme(for category: SillyStoryCategory) -> StoryTheme {
        switch category {
        case .mysteries: return .mystery
        case .spaceAndRobots: return .sciFi
        case .fairyTalesGoneWrong: return .fantasy
        case .animals, .holidays: return .adventure
        }
    }
}

extension RoadGame {
    /// The Markup Mode export saved with a Silly Story game, or nil.
    var markupExport: String? {
        extras?.first { $0.kind == StoryExtra.kindMarkup }?.text.flatMap { $0.isEmpty ? nil : $0 }
    }
}
