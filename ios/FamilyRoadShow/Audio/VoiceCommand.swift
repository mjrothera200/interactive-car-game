import Foundation

/// Everything the reader can say on the "What happens next?" screen of Audio Mode.
///
/// Audio Mode (for every story type: Mini, Short and Long) offers the reader a choice between the three
/// options on screen, so the main commands are `chooseOption` (1, 2 or 3) and `repeatOptions`. There is no
/// free-form idea and no "Change the Story" here; speech that is not recognised as a command is
/// `unrecognized`, and the app simply asks again.
enum VoiceCommand: Equatable {
    /// "1", "Option 1", "two", "the third one" ... The number is 1, 2 or 3.
    case chooseOption(Int)
    /// "Listen to the options again."
    case repeatOptions
    case playAgain
    case playChapterFromBeginning
    case playStoryFromBeginning
    case pause
    case endStory
    /// "Recap", "story so far", "catch me up": the narrator reads the saved recap of the story, then asks "What happens
    /// next?" again. Always recognised; when no recap exists the narrator says so (the Help list only mentions it when
    /// there is one).
    case recap
    case help
    case unrecognized
}

/// The answer to a yes-or-no question (the Welcome Back offer of a recap). Silence and anything unclear count as `.no`,
/// so the story simply carries on.
enum SpokenAnswer: Equatable {
    case yes
    case no
}

/// Deliberately simple, phrase-containment matching rather than anything
/// resembling real NLU -- this is a first pass meant to be field-tested and
/// tuned against what people actually say, not a finished grammar. Order
/// matters: longer/more specific phrases are checked before shorter ones
/// they'd otherwise be swallowed by (e.g. "listen to the options again" before
/// "play it again", "play the chapter again" before "play it again").
enum VoiceCommandParser {
    static func parse(_ raw: String) -> VoiceCommand {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return .unrecognized }

        if text.contains("help") || text.contains("what can i say") || text.contains("what can i do") {
            return .help
        }
        if isRecapRequest(text) {
            return .recap
        }
        if text.contains("options again") || text.contains("the options") || text.contains("hear the choices")
            || text.contains("choices again") || text == "options" || text == "choices" {
            return .repeatOptions
        }
        if text.contains("pause") || text.contains("come back later") {
            return .pause
        }
        if isEndStoryRequest(text) {
            return .endStory
        }
        if text.contains("whole story") || text.contains("entire story") || text.contains("from the very beginning") {
            return .playStoryFromBeginning
        }
        if text.contains("chapter again") || text.contains("chapter from the beginning") || text.contains("start of the chapter") {
            return .playChapterFromBeginning
        }
        if text.contains("play it again") || text.contains("say that again") || text.contains("repeat that") || text == "again" {
            return .playAgain
        }
        if let number = optionNumber(in: text) {
            return .chooseOption(number)
        }
        return .unrecognized
    }

    /// "Recap", including how speech recognition often hears it ("re cap", "wreck cap"), and the plain ways of asking:
    /// "story so far", "catch me up", "remind me", "what happened". "Wrap it up" is the ending, not a recap.
    static func isRecapRequest(_ text: String) -> Bool {
        let cleaned = text.replacingOccurrences(of: "[^a-z' ]", with: " ", options: .regularExpression)
            .split(separator: " ").joined(separator: " ")
        let phrases = [
            "recap", "re cap", "recapp", "wreck cap", "rec cap", "reek cap", "ree cap", "re-cap",
            "story so far", "so far", "catch me up", "catch up", "remind me", "summary", "summarize", "summarise",
            "what happened", "what has happened", "what's happened", "whats happened", "what did i miss", "where are we"
        ]
        return phrases.contains { cleaned.contains($0) }
    }

    /// The answer to "Would you like a quick recap?": a yes when the words say yes ("yes", "yeah", "sure", "please",
    /// "recap", "go ahead"), a no for everything else, including a no, "skip", "not now", silence and speech that is not
    /// clear. A "no" anywhere wins over a "yes" ("no thanks, maybe later").
    static func parseAnswer(_ raw: String) -> SpokenAnswer {
        let cleaned = raw.lowercased().replacingOccurrences(of: "[^a-z' ]", with: " ", options: .regularExpression)
        let tokens = cleaned.split(separator: " ").map(String.init)
        let noWords: Set<String> = ["no", "nope", "nah", "not", "skip", "don't", "dont", "never", "neither", "continue", "later"]
        if tokens.contains(where: { noWords.contains($0) }) { return .no }
        let yesWords: Set<String> = [
            "yes", "yeah", "yep", "yup", "yea", "sure", "please", "ok", "okay", "recap", "absolutely", "definitely", "certainly",
            "go", "do", "why", "correct", "affirmative", "alright", "ahead", "hear", "tell", "remind", "catch"
        ]
        if tokens.contains(where: { yesWords.contains($0) }) { return .yes }
        if isRecapRequest(cleaned) { return .yes }
        return .no
    }

    /// "End the story", including how speech recognition often hears it: "and the story", "in the story", "end story", or
    /// just "end" heard as "and" / "in" / "ended". A lone "and" (or "end", "the end") is accepted because it is only
    /// ever heard on this screen, where nothing else it could mean is a command.
    static func isEndStoryRequest(_ text: String) -> Bool {
        let cleaned = text.replacingOccurrences(of: "[^a-z' ]", with: " ", options: .regularExpression)
            .split(separator: " ").joined(separator: " ")
        let phrases = [
            "end the story", "end this story", "end story", "end my story", "end of the story", "ending the story",
            "finish the story", "finish this story", "finish story", "that's the end", "thats the end",
            "and the story", "and this story", "and story", "in the story", "n the story",
            "end it", "end now", "end here", "wrap up the story", "wrap it up", "conclude the story",
        ]
        if phrases.contains(where: { cleaned.contains($0) }) { return true }
        let lone: Set<String> = ["end", "and", "in", "ended", "ends", "the end", "an end", "and the", "and it", "and that"]
        return lone.contains(cleaned)
    }

    /// 1, 2 or 3 when the whole utterance is just a choice of option: "1", "option 2", "number three", "I want
    /// the second one", "option one please". Anything with other words in it is not a choice (nil), so
    /// "make it three dragons" does not pick option 3.
    static func optionNumber(in text: String) -> Int? {
        let cleaned = text.replacingOccurrences(of: "[^a-z0-9 ]", with: " ", options: .regularExpression)
        let tokens = cleaned.split(separator: " ").map(String.init)
        guard !tokens.isEmpty, tokens.count <= 7 else { return nil }

        let numbers: [String: Int] = ["1": 1, "one": 1, "first": 1, "2": 2, "two": 2, "second": 2, "3": 3, "three": 3, "third": 3]
        // Words that may surround the number without changing what it means.
        let fillers: Set<String> = [
            "option", "options", "number", "choice", "choose", "pick", "select", "take", "go", "with", "want", "like", "would",
            "i", "ill", "id", "ll", "d", "the", "please", "let", "lets", "us", "it", "is", "be", "that", "uh", "um", "okay", "ok",
            "yes", "yeah", "then"
        ]
        // "option to" / "option too" is how speech recognition often hears "option two".
        let hasOptionWord = tokens.contains { ["option", "number", "choice"].contains($0) }

        // "the third one": the "one" there is just a word, not option 1.
        let hasOrdinal = tokens.contains { ["first", "second", "third"].contains($0) }

        var found = Set<Int>()
        for token in tokens {
            if token == "one", hasOrdinal { continue }
            if let number = numbers[token] {
                found.insert(number)
            } else if token == "to" || token == "too" {
                if tokens.count == 1 || hasOptionWord { found.insert(2) } else { return nil }
            } else if !fillers.contains(token) {
                return nil
            }
        }
        return found.count == 1 ? found.first : nil
    }
}
