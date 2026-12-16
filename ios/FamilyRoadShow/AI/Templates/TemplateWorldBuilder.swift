import Foundation
import MLXLMCommon

// MARK: - World building for part 1 (Mode 2, all genres)
//
// A template line that holds only the tag `[WORLD]` (it sits in part 1, after the opening scene) asks for a
// few paragraphs about the world the hero lives in: the place and time the reader typed in the Setting box,
// seen through the genre (what a Mystery world is made of is not what a Fantasy world is made of).
//
// This is NOT a slot. A slot finishes a sentence the template started and is checked and retried; this call
// writes up to ten free sentences and nothing it writes is rejected. It also runs AFTER the part has been
// written and checked: the renderer only notes where the tag was (`TemplateRenderer.Result.worldAnchor`),
// the service calls `build` once with the finished text before that point as the story so far, and the
// paragraphs are added to the part afterwards. So the common-sense check (`TemplateSanity`) and the slot
// checks never see this text, a re-write of the part never calls the model again, and no existing slot is
// affected. The only checks it gets are mechanical clean-up (`tidy`) and the same last-resort content screen
// the whole part passes (`LocalLLMGuard.screenOutput`, applied by the service).
//
// The settings (temperature, Top-P, Top-K, token limits, sentence count) are in AppConfig (`localWorld...`).
// What the prompt asks for per genre is `profile(forGenre:)` below: the "attributes" list is the part to vary.

enum TemplateWorldBuilder {
    /// The tag a template uses, alone on a line: `[WORLD]`.
    static let tag = "WORLD"

    // MARK: What each genre asks for

    struct Profile {
        /// The style the model is told to write in ("Mystery").
        let style: String
        /// "Include details such as ..." in the prompt.
        let attributes: String
    }

    /// `genre` is `TemplateStoryState.genre`: mystery, romance, fantasy, scifi, adventure or horror.
    static func profile(forGenre genre: String) -> Profile {
        switch genre {
        case "romance":
            return Profile(style: "Romance",
                           attributes: "atmosphere, how people met and courted, the customs of friendship and love, and the places where people liked to gather")
        case "fantasy":
            return Profile(style: "Fantasy",
                           attributes: "the land and its wonders, who ruled it, how ordinary people lived and worked, and the old legends told by the fire")
        case "scifi":
            return Profile(style: "Science Fiction",
                           attributes: "the technology, how people lived, worked and traveled, who was in charge, and what people hoped for and worried about")
        case "adventure":
            return Profile(style: "Adventure",
                           attributes: "the landscape and the climate, the old legends of the region, the people who lived nearby, and how travelers got around")
        case "horror":
            return Profile(style: "Horror",
                           attributes: "the atmosphere, the old stories and superstitions the locals told about the place, and how the neighbors felt about it after dark")
        default:
            return Profile(style: "Mystery",
                           attributes: "atmosphere, society, and how people viewed crime and punishment")
        }
    }

    // MARK: The prompt

    /// The system prompt (the same wording as the tested `testWorldBuildingLong`).
    static let systemPrompt = """
        You are a storyteller writing a gentle story for all ages. Each message asks for the next piece of the story. \
        Your reply picks up exactly where the story so far ends: the story so far is already the beginning of your reply, \
        so you start with the next new sentence. Write ONLY the next piece: 2 or 3 short paragraphs, plain text only, \
        no headers, lists or markdown. Do not repeat anything from the story so far.
        """

    /// "in the 1930's", "in 1938", "in Medieval Times", or "" when the reader gave no time.
    static func timeframeText(_ timeframe: String) -> String {
        let trimmed = timeframe.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{2019}", with: "'")
        guard !trimmed.isEmpty else { return "" }
        if trimmed.range(of: #"^\d{3,4}'?s$"#, options: .regularExpression) != nil { return "in the " + trimmed }
        return StoryInput.timeframePhrase(trimmed)
    }

    /// The user message: who the hero is, where and when they live, what to describe, and the style.
    static func instruction(genre: String, hero: String, occupation: String, setting: SettingInput, landmarks: [String] = []) -> String {
        let profile = profile(forGenre: genre)
        var parts: [String] = []
        let job = occupation.trimmingCharacters(in: .whitespaces)
        if !job.isEmpty {
            let lowered = job.lowercased()
            let hasArticle = ["a ", "an ", "the "].contains { lowered.hasPrefix($0) }
            parts.append("\(hero) is \(hasArticle ? job : "a " + job).")
        }
        let time = timeframeText(setting.timeframe)
        let location = time.isEmpty ? setting.placePhrase : "\(setting.placePhrase) \(time)"
        parts.append("Describe the world where \(hero) lives, which is \(location).")
        // A ship or a station is not a city, even when its name is also a street or a district ("Star Ship Van Ness").
        // Its details are those of a vessel (decks, machines, crew), not "how people lived and who was in charge", which
        // read as a society and led the model to describe a city or a landscape.
        var attributes = profile.attributes
        if genre == "scifi" {
            switch TemplateStoryState.scifiKind(of: setting.place) {
            case "ship":
                attributes = "the long corridors and decks, the machines, the air and power systems, the lights, the crew and their daily duties, and what the crew hoped for and worried about on the voyage"
                parts.append("In this story \(setting.placePhrase) is a spaceship, not a city, a street or a country: describe the world aboard the ship, such as its decks, its crew, its machines and the daily life of the people on board. Do not describe any city or country.")
            case "station":
                attributes = "the long corridors and rings, the machines, the air and power systems, the lights, the crew and their daily duties, and what the crew hoped for and worried about"
                parts.append("In this story \(setting.placePhrase) is a space station, not a city, a street or a country: describe the world aboard the station, such as its rings, its crew, its machines and the daily life of the people on board. Do not describe any city or country.")
            default: break
            }
        }
        parts.append("Include details such as \(attributes).")
        // Said again on purpose: with the place named only once, the small model sometimes drifted to another city.
        parts.append("Everything you describe must be in \(location), and nowhere else.")
        // The world is background only: no named people (a named explorer or ruler reads like a second cast) and no plot.
        parts.append("Do not name any person.")
        // Names for colour only (see TemplateLandmarks): they are offered, not required, and add no events.
        if !landmarks.isEmpty { parts.append("You may mention places there, such as \(TemplateLandmarks.promptList(landmarks)).") }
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

    /// Writes the world paragraphs once. Never throws and never rejects: a failed call or an empty reply gives
    /// an empty `text`, and the part is simply left as it was.
    static func build(genre: String, heroName: String, occupation: String, setting: SettingInput, storySoFar: String, landmarks: [String] = []) async -> Outcome {
        var outcome = Outcome()
        outcome.systemPrompt = systemPrompt
        outcome.instruction = instruction(genre: genre, hero: heroName, occupation: occupation, setting: setting, landmarks: landmarks)
        let trimmedStory = storySoFar.trimmingCharacters(in: .whitespacesAndNewlines)
        // The model continues the story so far, so there must be some; a template with the tag at the very top gets a neutral line.
        outcome.prefill = trimmedStory.isEmpty ? "It was an ordinary day in \(setting.placePhrase)." : trimmedStory

        var parameters = GenerateParameters(maxTokens: AppConfig.localWorldMaxTokens, temperature: AppConfig.localWorldTemperature)
        parameters.topP = AppConfig.localWorldTopP
        parameters.topK = AppConfig.localWorldTopK
        parameters.minP = 0
        parameters.repetitionPenalty = AppConfig.localWorldRepetitionPenalty
        parameters.repetitionContextSize = AppConfig.localWorldRepetitionContextSize
        parameters.prefillStepSize = 512
        outcome.settings = "maxTokens \(AppConfig.localWorldMaxTokens), minNewTokens \(AppConfig.localWorldMinTokens), sentences \(AppConfig.localWorldSentences), temperature \(AppConfig.localWorldTemperature), topP \(AppConfig.localWorldTopP), topK \(AppConfig.localWorldTopK), repetitionPenalty \(AppConfig.localWorldRepetitionPenalty.map { "\($0)" } ?? "off"), repetitionContextSize \(AppConfig.localWorldRepetitionContextSize)"

        let started = Date()
        do {
            outcome.rawReply = try await MLXModelProvider.shared.respond(
                continuing: outcome.prefill,
                to: outcome.instruction,
                instructions: outcome.systemPrompt,
                generateParameters: parameters,
                minNewTokens: AppConfig.localWorldMinTokens,
                stopAfterSentences: AppConfig.localWorldSentences,
                stopAtBlankLine: false
            )
        } catch {
            outcome.seconds = Date().timeIntervalSince(started)
            outcome.notes.append("the call failed (\(error.localizedDescription)); nothing was added")
            return outcome
        }
        outcome.seconds = Date().timeIntervalSince(started)
        let cleaned = tidy(outcome.rawReply)
        outcome.text = cleaned.text
        outcome.notes.append(contentsOf: cleaned.notes)
        return outcome
    }

    // MARK: Clean-up (mechanical only; nothing is rejected for its content)

    /// Plain text in clean paragraphs: no markdown marks or list bullets, no `<<<END>>>` tail, one blank line
    /// between paragraphs, and a last sentence that was cut off by the token limit is dropped. Under
    /// `minimumWords` words what is left is not worth adding and `text` is empty.
    static func tidy(_ reply: String, minimumWords: Int = 20) -> (text: String, notes: [String]) {
        var notes: [String] = []
        var text = reply
        if let end = text.range(of: "<<<END>>>") {
            text = String(text[..<end.lowerBound])
            notes.append("cut at <<<END>>>")
        }
        let marks: Set<Character> = ["*", "#", "`", "_", "\u{FFFD}"]
        if text.contains(where: { marks.contains($0) }) {
            text = String(text.filter { !marks.contains($0) })
            notes.append("markdown marks removed")
        }
        var lines: [String] = []
        for rawLine in text.components(separatedBy: .newlines) {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if let bullet = line.range(of: #"^([-•]|\d+[.)])\s+"#, options: .regularExpression) { line.removeSubrange(bullet) }
            while line.contains("  ") { line = line.replacingOccurrences(of: "  ", with: " ") }
            if !line.isEmpty { lines.append(line) }
        }
        var joined = lines.joined(separator: "\n\n")
        // A reply stopped by the token limit ends in the middle of a sentence: drop that last piece.
        let closers: Set<Character> = ["\"", "\u{201D}", "\u{2019}", "'", ")"]
        if let last = joined.last, !".!?".contains(last), !(closers.contains(last) && joined.dropLast().last.map { ".!?".contains($0) } == true) {
            var cut: String.Index?
            var index = joined.endIndex
            while index > joined.startIndex {
                index = joined.index(before: index)
                if ".!?".contains(joined[index]) {
                    var end = joined.index(after: index)
                    while end < joined.endIndex, closers.contains(joined[end]) { end = joined.index(after: end) }
                    cut = end
                    break
                }
            }
            if let cut, wordCount(String(joined[..<cut])) >= minimumWords {
                joined = String(joined[..<cut])
                notes.append("unfinished last sentence dropped")
            }
        }
        if wordCount(joined) < minimumWords {
            notes.append("only \(wordCount(joined)) words came back; nothing was added")
            return ("", notes)
        }
        // A paragraph of one line is the exception in a story: a very short paragraph from the model is joined to its neighbour, and a
        // short opening fragment that is only a comparison ("It was like a slow dance under the twilight.") is dropped.
        var paragraphs = joined.components(separatedBy: "\n\n")
        if paragraphs.count > 1 {
            if wordCount(paragraphs[0]) <= 15,
               paragraphs[0].range(of: #"^(it (was|felt|seemed) (like|as if|as though)|like an? )"#, options: [.regularExpression, .caseInsensitive]) != nil {
                paragraphs.removeFirst()
                notes.append("a short opening fragment dropped")
            }
            var merged: [String] = []
            var carry = ""
            var joinedShort = false
            for paragraph in paragraphs {
                if wordCount(paragraph) < 20 {
                    if merged.isEmpty { carry += (carry.isEmpty ? "" : " ") + paragraph } else { merged[merged.count - 1] += " " + paragraph }
                    joinedShort = true
                } else {
                    merged.append((carry.isEmpty ? "" : carry + " ") + paragraph)
                    carry = ""
                }
            }
            if !carry.isEmpty { merged.append(carry) }
            if joinedShort { notes.append("a short paragraph joined to its neighbour") }
            joined = merged.joined(separator: "\n\n")
        }
        return (joined, notes)
    }

    private static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }

    // MARK: Adding the paragraphs to the part

    /// Puts the world paragraphs after the first `anchor` paragraphs of a finished part. With `marked` true the
    /// new paragraphs are wrapped in the model's markers, so the console log shows them as model text.
    static func inserting(_ world: String, into part: String, afterParagraph anchor: Int, marked: Bool, tag: String? = nil) -> String {
        var paragraphs = part.components(separatedBy: "\n\n")
        let tagText = tag.map { TemplateMark.tag($0) } ?? ""
        let added = world.components(separatedBy: "\n\n").filter { !$0.isEmpty }.map { paragraph in
            marked ? tagText + String(TemplateMark.modelOpen) + paragraph + String(TemplateMark.modelClose) : paragraph
        }
        let index = min(max(anchor, 0), paragraphs.count)
        paragraphs.insert(contentsOf: added, at: index)
        return paragraphs.joined(separator: "\n\n")
    }

    // MARK: Console log

    static func logBlock(genre: String, outcome: Outcome, screened: String?) -> String {
        var lines = ["[FamilyRoadShow/TEMPLATES] ===== WORLD BUILDING | \(genre) | \(String(format: "%.1f", outcome.seconds)) s ====="]
        lines.append("settings: \(outcome.settings)")
        if AppConfig.logTemplatePrompts {
            lines.append("SYSTEM: \(outcome.systemPrompt)")
            lines.append("INSTRUCTION: \(outcome.instruction)")
            lines.append("PREFILL ENDS: ...\(String(outcome.prefill.suffix(160)).replacingOccurrences(of: "\n", with: "\\n"))")
            lines.append("RAW REPLY: \(outcome.rawReply.replacingOccurrences(of: "\n", with: " / "))")
        }
        if let screened {
            lines.append("RESULT: not added, the content screen stopped it (\(screened))")
        } else if outcome.text.isEmpty {
            lines.append("RESULT: nothing added" + (outcome.notes.isEmpty ? "" : " (" + outcome.notes.joined(separator: "; ") + ")"))
        } else {
            let words = wordCount(outcome.text)
            lines.append("RESULT: added \(words) words" + (outcome.notes.isEmpty ? "" : " (" + outcome.notes.joined(separator: "; ") + ")"))
        }
        return lines.joined(separator: "\n")
    }
}
