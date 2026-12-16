import Foundation
import MLXLMCommon

// MARK: - Scenery paragraphs for parts 3 to 5 (Mode 2)
//
// Part 1 has `[WORLD]` and part 2 has `[HERO]`: a few sentences the model writes about the world and the hero. Parts 3 to 5
// had only noun phrases from the flavor lists inside template sentences, so they read much flatter than parts 1 and 2.
// A template line that holds only one of these tags asks for a few sentences of SCENERY for that part:
//
//   [ROAD]      part 3: the country the travelers cross on the long road
//   [PLACE]     part 4: the far place itself (its age, its stones, its light, its air)
//   [ROADHOME]  part 5: the same country on the way home
//
// It works exactly like `[WORLD]` (see TemplateWorldBuilder): it is not a slot, it runs once after the part has been written
// and checked, nothing it writes is rejected (only the mechanical clean-up and the last-resort content screen apply), and the
// paragraph is added where the tag stood. The prompt asks for looks, sounds, smells and light only: no person, no event, no
// danger, and it does not say whether anyone is there, so the plot cannot change. Settings: the `localWorld...` sampling values;
// the sentence count and the on/off switch are `AppConfig.localScenery...`.

enum TemplateSceneryBuilder {
    /// The tags a template may use, each alone on a line.
    static let tags: [String] = ["ROAD", "PLACE", "ROADHOME"]

    static let systemPrompt = """
        You are a storyteller writing a gentle story for all ages. Each message asks you to describe a piece of scenery. \
        Your reply picks up exactly where the story so far ends: the story so far is already the beginning of your reply, \
        so you start with the next new sentence. Write ONLY a description of how the scenery looks, sounds and smells, in plain text, \
        no headers, lists or markdown. Do not describe anything that happens, any conversation, any person or any danger, \
        and do not move the plot forward. Do not name anyone.
        """

    /// True when a place name is clearly outdoors ("Grant Park", "Navy Pier", "State Street", "the Chicago Riverfront"). Words that name a
    /// building or a room are checked first, so "the garden shed" and "the old mill house" stay indoors; a name with none of the
    /// words either way (and an empty name) keeps the indoor wording.
    static func isOutdoorPlace(_ name: String) -> Bool {
        let words = Set(name.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        let indoor: Set<String> = ["shed", "house", "hall", "study", "cellar", "room", "attic", "tower", "workshop", "boathouse", "staircase", "stairs",
                                   "library", "station", "museum", "church", "cathedral", "theater", "theatre", "hotel", "inn", "cafe", "shop", "store",
                                   "office", "school", "bank", "barn", "mill", "conservatory", "gallery", "depot", "terminal", "building", "mansion", "palace", "castle"]
        if !words.isDisjoint(with: indoor) { return false }
        let outdoor: Set<String> = ["park", "garden", "gardens", "street", "avenue", "boulevard", "road", "lane", "alley", "square", "plaza", "bridge", "pier",
                                    "riverfront", "river", "lake", "lakefront", "beach", "shore", "harbor", "harbour", "waterfront", "hill", "hills", "field",
                                    "forest", "woods", "cemetery", "common", "green", "quay", "dock", "docks", "wharf", "canal", "boardwalk", "promenade",
                                    "mile", "embankment", "island", "trail", "path", "fountain", "memorial", "monument", "market", "marketplace", "yard", "drive"]
        return !words.isDisjoint(with: outdoor)
    }

    /// What each tag describes in each genre: the way (part 3), the far place (part 4) and the way back (part 5), as the start of the
    /// instruction, followed by what may be said about it. `kind` is the kind of setting the story was drawn for ("ship", "station",
    /// "colony", "city"; "sea", "mountain", "desert", "jungle"; "house", "cabin", "shore"), empty for the other genres.
    private static func scene(tag: String, genre: String, kind: String, placeName: String, location: String) -> (describe: String, say: String) {
        let name = placeName.trimmingCharacters(in: .whitespaces)
        switch genre {
        case "mystery", "romance":
            let gentle = genre == "romance"
            switch tag {
            case "PLACE":
                // The far place is one of the built-in rooms ("the old study") or a real place the model named ("Grant Park",
                // "Navy Pier"): an outdoor place gets outdoor wording, since "walls and floor" turned a park into a stone floor.
                let say = isOutdoorPlace(name)
                    ? "It is outdoors. Say only how it looks and feels: its age, its paths and ground, the trees and plants, the benches, railings and other small objects, the open sky and the light, the sounds and the smell of the air. Do not describe walls, a floor or furniture. Do not say whether anyone is there. Do not mention a clue, a secret or any danger."
                    : "Say only how it looks and feels: its age, its walls and floor, the furniture and the small objects in it, the light, the sounds and the smell of the air. Do not say whether anyone is there. Do not mention a clue, a secret or any danger."
                return ("Describe \(name.isEmpty ? "a quiet place" : name), a place in \(location).", say)
            case "ROADHOME":
                return ("Describe the streets and lanes of \(location) in the evening, as they look on the way home at the end of a long day.",
                        "Say only how it looks and feels: the buildings, the lamps coming on, the pavement, the trees, the evening light, the sounds and the smells in the air.")
            default:
                return ("Describe the streets and lanes of \(location) \(gentle ? "on a pleasant walk" : "between one place and the next").",
                        "Say only how it looks and feels: the buildings, the shop fronts, the pavement, the trees and gardens, the light, the sounds and the smells in the air.")
            }
        case "scifi":
            let vessel = kind == "ship" || kind == "station"
            switch tag {
            case "PLACE":
                return ("Describe \(name.isEmpty ? "a locked storeroom" : name), a place in \(location).",
                        "Say only how it looks and feels: its walls, its shelves and machines, the lights, the hum and the air. Do not say whether anyone is there. Do not mention any danger or any alarm.")
            case "ROADHOME":
                return (vessel ? "Describe the long corridors and decks of \(location) on the way back."
                               : "Describe the streets and walkways of \(location) on the way back, as the light fades.",
                        vessel ? "Say only how it looks and feels: the walls and floors, the lights, the hum of the machines, the air."
                               : "Say only how it looks and feels: the buildings, the lights, the machines, the sounds and the air.")
            default:
                return (vessel ? "Describe the long corridors and decks of \(location), along the way from one end to the other."
                               : "Describe the streets and walkways of \(location), along the way from one place to another.",
                        vessel ? "Say only how it looks and feels: the walls and floors, the lights, the hatches, the hum of the machines, the air."
                               : "Say only how it looks and feels: the buildings, the lights, the machines, the plants and the sky, the sounds and the air.")
            }
        case "adventure":
            let land: String
            switch kind {
            case "sea": land = "the shore and the sea"
            case "mountain": land = "the mountains and their paths"
            case "desert": land = "the desert"
            default: land = "the jungle"
            }
            switch tag {
            case "PLACE":
                return ("Describe \(name.isEmpty ? "an old and lonely place" : name), an old and lonely place in \(location).",
                        "Say only how it looks and feels: its age, its stones or walls, the plants growing among them, the light, the sounds and the air. Do not say whether anyone is there. Do not mention a treasure, a trap or any danger.")
            case "ROADHOME":
                // Every Adventure mission is a tomb, temple or cave: the way back (part 5) runs through its passages and halls and ends
                // outside only after the reward, so the paragraph describes the inside. (The outdoor road home is a template sentence.)
                return ("Describe the old passages, stairs and halls leading out of \(name.isEmpty ? "an old hidden place" : name) in \(location), on the way back out.",
                        "Say only how it looks and feels: the old stone walls and floor, the dust, the dim light, the sounds and the smell of the air. Stay inside, do not describe the outdoors.")
            default:
                return ("Describe \(land) along a long trail through \(location).",
                        "Say only how it looks and feels: the shape of the land, the plants, the birds and animals, the trail itself, the light, the sounds and the smells in the air.")
            }
        case "horror":
            let outdoors = kind == "cabin" || kind == "shore"
            switch tag {
            case "PLACE":
                return ("Describe \(name.isEmpty ? "an old room" : name), an old and quiet place in \(location).",
                        "Say only how it looks and feels: its age, its walls and floor, the old furniture and dust, the dim light, the sounds and the smell of the air. Do not say whether anyone is there. Do not mention a ghost, a monster or any danger.")
            case "ROADHOME":
                return (outdoors ? "Describe the path through \(location) on the way back, in the gray light of early morning."
                                 : "Describe the old halls and stairs of \(location) on the way back, in the gray light of early morning.",
                        "Say only how it looks and feels: the old wood and stone, the dim light, the sounds and the smell of the air.")
            default:
                // Part 3 happens inside a cabin (its halls, stairs and rooms); only a shore is walked outdoors. The way back (part 5) ends outside.
                return (kind == "shore" ? "Describe the paths and trees (or the shore) around \(location), along the way from one place to another."
                                        : "Describe the old halls, stairs and rooms of \(kind == "cabin" ? "an old cabin in " : "")\(location), along the way from one room to another.",
                        kind == "shore" ? "Say only how it looks and feels: the old wood and stone, the plants or the wallpaper, the dim light, the sounds and the smell of the air."
                                        : "Say only how it looks and feels: the old wood and stone, the wallpaper, the dim light, the sounds and the smell of the air. Stay inside, do not describe the outdoors.")
            }
        default:
            switch tag {
            case "PLACE":
                return ("Describe \(name.isEmpty ? "an old and lonely place" : name), an old and lonely place in \(location).",
                        "Say only how it looks and feels: its age, its stones or walls, the plants growing among them, the light, the sounds and the air. Do not say whether anyone is there. Do not mention a treasure, a trap or any danger.")
            case "ROADHOME":
                return ("Describe the countryside along a long road in \(location), as it looks on the way back at the end of a long day.",
                        "Say only how it looks and feels: the land, the plants, the birds and animals, the evening light, the sounds and the smells in the air.")
            default:
                return ("Describe the countryside along a long road that leads away from home across \(location).",
                        "Say only how it looks and feels: the shape of the land, the plants, the birds and animals, the old road itself, the light, the sounds and the smells in the air.")
            }
        }
    }

    /// The user message. `placeName` is the far place of the story ("the Standing Stones"), used by `[PLACE]` only.
    static func instruction(tag: String, genre: String, placeName: String, setting: SettingInput, kind: String = "") -> String {
        let profile = TemplateWorldBuilder.profile(forGenre: genre)
        let time = TemplateWorldBuilder.timeframeText(setting.timeframe)
        let location = time.isEmpty ? setting.placePhrase : "\(setting.placePhrase) \(time)"
        let text = scene(tag: tag, genre: genre, kind: kind, placeName: placeName, location: location)
        var parts: [String] = [text.describe, text.say]
        // Said again on purpose (as in the world prompt): the small model drifts to another place when it is named once.
        parts.append("Everything you describe must be in \(location), and nowhere else.")
        parts.append("Do not name any person and do not describe anything that happens. Write complete sentences.")
        parts.append("Write in the style of \(profile.style).")
        return parts.joined(separator: "  ")
    }

    /// Writes one scenery paragraph. Never throws and never rejects: a failed call or an empty reply gives an empty `text`.
    static func build(tag: String, genre: String, placeName: String, setting: SettingInput, storySoFar: String, kind: String = "") async -> TemplateWorldBuilder.Outcome {
        var outcome = TemplateWorldBuilder.Outcome()
        outcome.systemPrompt = systemPrompt
        outcome.instruction = instruction(tag: tag, genre: genre, placeName: placeName, setting: setting, kind: kind)
        let trimmedStory = storySoFar.trimmingCharacters(in: .whitespacesAndNewlines)
        outcome.prefill = trimmedStory.isEmpty ? "The road went on." : trimmedStory

        var parameters = GenerateParameters(maxTokens: AppConfig.localSceneryMaxTokens, temperature: AppConfig.localWorldTemperature)
        parameters.topP = AppConfig.localWorldTopP
        parameters.topK = AppConfig.localWorldTopK
        parameters.minP = 0
        parameters.repetitionPenalty = AppConfig.localWorldRepetitionPenalty
        parameters.repetitionContextSize = AppConfig.localWorldRepetitionContextSize
        parameters.prefillStepSize = 512
        outcome.settings = "maxTokens \(AppConfig.localSceneryMaxTokens), minNewTokens \(AppConfig.localSceneryMinTokens), sentences \(AppConfig.localScenerySentences), temperature \(AppConfig.localWorldTemperature)"

        let started = Date()
        do {
            outcome.rawReply = try await MLXModelProvider.shared.respond(
                continuing: outcome.prefill,
                to: outcome.instruction,
                instructions: outcome.systemPrompt,
                generateParameters: parameters,
                minNewTokens: AppConfig.localSceneryMinTokens,
                stopAfterSentences: AppConfig.localScenerySentences,
                stopAtBlankLine: false
            )
        } catch {
            outcome.seconds = Date().timeIntervalSince(started)
            outcome.notes.append("the call failed (\(error.localizedDescription)); nothing was added")
            return outcome
        }
        outcome.seconds = Date().timeIntervalSince(started)
        let cleaned = TemplateWorldBuilder.tidy(outcome.rawReply, minimumWords: 15)
        outcome.text = cleaned.text
        outcome.notes.append(contentsOf: cleaned.notes)
        return outcome
    }

    static func logBlock(tag: String, genre: String, outcome: TemplateWorldBuilder.Outcome, screened: String?) -> String {
        var lines = ["[FamilyRoadShow/TEMPLATES] ===== SCENERY [\(tag)] | \(genre) | \(String(format: "%.1f", outcome.seconds)) s ====="]
        lines.append("settings: \(outcome.settings)")
        if AppConfig.logTemplatePrompts {
            lines.append("INSTRUCTION: \(outcome.instruction)")
            lines.append("PREFILL ENDS: ...\(String(outcome.prefill.suffix(160)).replacingOccurrences(of: "\n", with: "\\n"))")
            lines.append("RAW REPLY: \(outcome.rawReply.replacingOccurrences(of: "\n", with: " / "))")
        }
        if let screened {
            lines.append("RESULT: not added, the content screen stopped it (\(screened))")
        } else if outcome.text.isEmpty {
            lines.append("RESULT: nothing added" + (outcome.notes.isEmpty ? "" : " (" + outcome.notes.joined(separator: "; ") + ")"))
        } else {
            lines.append("RESULT: added \(outcome.text.split(whereSeparator: { $0.isWhitespace }).count) words" + (outcome.notes.isEmpty ? "" : " (" + outcome.notes.joined(separator: "; ") + ")"))
        }
        return lines.joined(separator: "\n")
    }
}
