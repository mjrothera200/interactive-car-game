import Foundation
import MLXLMCommon

// MARK: - Character development for part 2 (Mode 2, all genres)
//
// A template line that holds only the tag `[HERO]` (it sits in part 2, after the paragraph that carries the
// reader's choice) asks for a few paragraphs of interesting facts about the hero: who the hero is, seen through the
// hero's occupation, the place and the time the reader typed in, and the genre.
//
// This follows the same pattern as world building (`TemplateWorldBuilder`) and is separate from it: it is not a slot,
// it has its own settings (`AppConfig.localCharacter...`) and its own genre attributes (`profile(forGenre:)`), nothing it
// writes is rejected, and it runs AFTER the part has been written and checked. The renderer only notes where the tag
// stood (`TemplateRenderer.Result.characterAnchor`); the service calls `build` once with the finished text before that
// point as the story so far, and adds the paragraphs afterwards. So the common-sense check and the slot checks never
// see this text, a re-write of the part never calls the model again, and no existing tag is affected. The only checks it
// gets are mechanical clean-up (`TemplateWorldBuilder.tidy`, shared and unchanged) and the content screen the whole
// part passes (`LocalLLMGuard.screenOutput`, applied by the service).
//
// Unlike world building it is NOT given the story so far to continue. A first version continued part 2's text and the model
// kept telling the story (it found a clue and invented new people). Now it gets a short code-written lead sentence about the
// hero as the start of its reply, a system prompt that asks for a portrait of the hero only, and nothing about the plot.
//
// What the model is told besides the hero's job, place and time: the hero's gender (so it uses the right pronouns), the
// reader's own words about the hero (the Hero box's further description), and the trait and habit that part 1 already
// wrote (so the new facts do not contradict them).

enum TemplateCharacterBuilder {
    /// The tag a template uses, alone on a line: `[HERO]`.
    static let tag = "HERO"

    // MARK: What each genre asks for

    struct Profile {
        /// The style the model is told to write in ("Mystery").
        let style: String
        /// "such as ..." in the prompt.
        let attributes: String
    }

    /// `genre` is `TemplateStoryState.genre`: mystery, romance, fantasy, scifi, adventure or horror.
    static func profile(forGenre genre: String) -> Profile {
        switch genre {
        case "romance":
            return Profile(style: "Romance",
                           attributes: "what they love about their work and their daily routine, a disappointment in love told gently, what they hope to find in a partner, and the friends who know them best")
        case "fantasy":
            return Profile(style: "Fantasy",
                           attributes: "their family and where they grew up, a hidden talent, an old doubt they carry, and a secret hope")
        case "scifi":
            return Profile(style: "Science Fiction",
                           attributes: "where they trained and how they came to their work, a skill or gadget they rely on, what they miss about home, and a quirk their crewmates tease them about")
        case "adventure":
            return Profile(style: "Adventure",
                           attributes: "how they first fell in love with old maps and legends, an earlier expedition they remember, a skill they are proud of, and a superstition they cannot shake")
        case "horror":
            return Profile(style: "Horror",
                           attributes: "their sense of humor, how they act when nervous, a harmless fear they joke about, and what they have always thought of ghost stories")
        default:
            return Profile(style: "Mystery",
                           attributes: "how they came to their work, a puzzle they once solved, a strength and a small weakness, and what their neighbors think of them")
        }
    }

    // MARK: The prompt

    /// The system prompt: a portrait of the hero, not a continuation of the story.
    static let systemPrompt = """
        You are a storyteller writing a gentle story for all ages. Your message asks you to tell the reader about the hero of the story: \
        who the hero is, what the hero is like and what the hero's life has been like so far. Write ONLY about the hero, in 2 or 3 short \
        paragraphs of plain text, no headers, lists or markdown. Describe the hero's background, habits and character only. Do not \
        describe a scene, an action, a conversation or anything that is happening now, and do not move the plot forward: no clue, crime, \
        quest, journey, danger or discovery. Do not give a name to anyone but the hero.
        """

    /// The first sentence of the reply, written by code: it turns the model to the hero and is part of the text that is added.
    static func lead(hero: String) -> String {
        // Plain openers that turn the model to the hero's past; the old "more than met the eye" was the review's cliche.
        [
            "\(hero) had a history that few people knew about.",
            "Long before today, \(hero)'s life had taken its shape.",
            "Not everything about \(hero) could be seen at a glance.",
            "\(hero)'s past had left its mark in small ways."
        ].randomElement() ?? "\(hero) had a history that few people knew about."
    }

    /// The user message. `gender` is "man", "woman" or nil (unknown); `heroDetail` is the Hero box's further description;
    /// `knownFacts` is what part 1 already says about the hero.
    static func instruction(genre: String, hero: String, gender: String?, occupation: String, heroDetail: String,
                            setting: SettingInput, knownFacts: String, landmarks: [String] = []) -> String {
        let profile = profile(forGenre: genre)
        var parts: [String] = []
        let job = occupation.trimmingCharacters(in: .whitespaces)
        if job.isEmpty {
            parts.append("\(hero) is the hero of the story.")
        } else {
            let lowered = job.lowercased()
            let hasArticle = ["a ", "an ", "the "].contains { lowered.hasPrefix($0) }
            parts.append("\(hero) is \(hasArticle ? job : "a " + job).")
        }
        let time = TemplateWorldBuilder.timeframeText(setting.timeframe)
        let location = time.isEmpty ? setting.placePhrase : "\(setting.placePhrase) \(time)"
        parts.append("\(hero) lives in \(location).")
        if genre == "scifi" {
            switch TemplateStoryState.scifiKind(of: setting.place) {
            case "ship": parts.append("In this story \(setting.placePhrase) is a spaceship, not a city or a country: \(hero)'s everyday life is aboard the ship.")
            case "station": parts.append("In this story \(setting.placePhrase) is a space station, not a city or a country: \(hero)'s everyday life is aboard the station.")
            default: break
            }
        }
        parts.append("Tell the reader about \(hero)'s life before today by inventing interesting facts, such as \(profile.attributes).")
        switch gender {
        case "man": parts.append("Refer to \(hero) as he, him and his.")
        case "woman": parts.append("Refer to \(hero) as she, her and hers.")
        default: parts.append("Do not use he, she, him or her for \(hero); use the name.")
        }
        let about = heroDetail.trimmingCharacters(in: .whitespaces)
        if !about.isEmpty { parts.append("More about \(hero): \(about).") }
        let known = knownFacts.trimmingCharacters(in: .whitespacesAndNewlines)
        if !known.isEmpty { parts.append("The story has already said: \(known)  Do not contradict this.") }
        parts.append("Describe only who \(hero) is and what \(hero)'s life has been like. Do not describe anything happening now and do not add to the plot.")
        // Said on purpose: with the place named only once, the small model sometimes drifted to another city.
        parts.append("Everything you describe must fit \(location), and nowhere else.")
        // Names for colour only (see TemplateLandmarks): places that are part of the hero's ordinary life, no events.
        if !landmarks.isEmpty { parts.append("You may mention places there that are part of \(hero)'s everyday life, such as \(TemplateLandmarks.promptList(landmarks)).") }
        let detail = setting.detail.trimmingCharacters(in: .whitespaces)
        if !detail.isEmpty { parts.append("More about the setting: \(detail).") }
        parts.append("Write in the style of \(profile.style).")
        return parts.joined(separator: "  ")
    }

    // MARK: The call

    struct Outcome {
        /// The paragraphs to add (blank-line separated); empty when nothing usable came back.
        var text = ""
        var seconds = 0.0
        var rawReply = ""
        var systemPrompt = ""
        var instruction = ""
        var prefill = ""
        var settings = ""
        /// What `tidy` did, or why there is no text.
        var notes: [String] = []
    }

    /// Writes the character paragraphs once. Never throws and never rejects: a failed call or an empty reply gives
    /// an empty `text`, and the part is simply left as it was.
    static func build(genre: String, heroName: String, gender: String?, occupation: String, heroDetail: String,
                      setting: SettingInput, knownFacts: String, landmarks: [String] = []) async -> Outcome {
        var outcome = Outcome()
        outcome.systemPrompt = systemPrompt
        outcome.instruction = instruction(genre: genre, hero: heroName, gender: gender, occupation: occupation, heroDetail: heroDetail,
                                          setting: setting, knownFacts: knownFacts, landmarks: landmarks)
        // The reply starts after a short lead sentence about the hero (not after the story), so the model writes a portrait.
        outcome.prefill = lead(hero: heroName)

        var parameters = GenerateParameters(maxTokens: AppConfig.localCharacterMaxTokens, temperature: AppConfig.localCharacterTemperature)
        parameters.topP = AppConfig.localCharacterTopP
        parameters.topK = AppConfig.localCharacterTopK
        parameters.minP = 0
        parameters.repetitionPenalty = AppConfig.localCharacterRepetitionPenalty
        parameters.repetitionContextSize = AppConfig.localCharacterRepetitionContextSize
        parameters.prefillStepSize = 512
        outcome.settings = "maxTokens \(AppConfig.localCharacterMaxTokens), minNewTokens \(AppConfig.localCharacterMinTokens), sentences \(AppConfig.localCharacterSentences), temperature \(AppConfig.localCharacterTemperature), topP \(AppConfig.localCharacterTopP), topK \(AppConfig.localCharacterTopK), repetitionPenalty \(AppConfig.localCharacterRepetitionPenalty.map { "\($0)" } ?? "off"), repetitionContextSize \(AppConfig.localCharacterRepetitionContextSize)"

        let started = Date()
        do {
            outcome.rawReply = try await MLXModelProvider.shared.respond(
                continuing: outcome.prefill,
                to: outcome.instruction,
                instructions: outcome.systemPrompt,
                generateParameters: parameters,
                minNewTokens: AppConfig.localCharacterMinTokens,
                stopAfterSentences: AppConfig.localCharacterSentences,
                stopAtBlankLine: false
            )
        } catch {
            outcome.seconds = Date().timeIntervalSince(started)
            outcome.notes.append("the call failed (\(error.localizedDescription)); nothing was added")
            return outcome
        }
        outcome.seconds = Date().timeIntervalSince(started)
        let cleaned = TemplateWorldBuilder.tidy(outcome.rawReply)
        // The lead sentence is part of what is added; nothing is added when the model wrote nothing usable.
        outcome.text = cleaned.text.isEmpty ? "" : outcome.prefill + " " + cleaned.text
        outcome.notes.append(contentsOf: cleaned.notes)
        return outcome
    }

    // MARK: Console log

    static func logBlock(genre: String, outcome: Outcome, screened: String?) -> String {
        var lines = ["[FamilyRoadShow/TEMPLATES] ===== CHARACTER DEVELOPMENT | \(genre) | \(String(format: "%.1f", outcome.seconds)) s ====="]
        lines.append("settings: \(outcome.settings)")
        if AppConfig.logTemplatePrompts {
            lines.append("SYSTEM: \(outcome.systemPrompt)")
            lines.append("INSTRUCTION: \(outcome.instruction)")
            lines.append("PREFILL ENDS: ...\(String(outcome.prefill.suffix(160)).replacingOccurrences(of: "\n", with: "\\n"))")
            lines.append("RAW REPLY: \(outcome.rawReply.replacingOccurrences(of: "\n", with: " / "))")
        }
        let notes = outcome.notes.isEmpty ? "" : " (" + outcome.notes.joined(separator: "; ") + ")"
        if let screened {
            lines.append("RESULT: not added, the content screen stopped it (\(screened))")
        } else if outcome.text.isEmpty {
            lines.append("RESULT: nothing added" + notes)
        } else {
            let words = outcome.text.split(whereSeparator: { $0.isWhitespace }).count
            lines.append("RESULT: added \(words) words" + notes)
        }
        return lines.joined(separator: "\n")
    }
}
