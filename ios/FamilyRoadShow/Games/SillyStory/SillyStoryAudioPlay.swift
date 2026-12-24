import Foundation

/// One round of Silly Story played hands-free in Audio Mode: what the host needs to run it (see the "Silly Story host"
/// part of `AudioModeController`). The host greets the family, reads the title and the Starring cast, asks each player
/// by name for each word, listens (the Word Countdown Timer caps every listen, because the microphone can't stay open
/// for ever), says the word back, then saves the game and narrates the finished story.
struct SillyStoryAudioPlay {
    let template: SillyStoryTemplate
    let trip: Trip?
    let players: [Player]
    let casting: [String: Player?]
    let short: Bool
    let timed: Bool

    /// How long the host listens for a word when the Word Countdown Timer is off (still capped, then asked again once).
    static let untimedListenSeconds = 30

    var slots: [SillyStoryTemplate.WordSlot] { template.slots(short: short) }
    var askedOf: [String: Player] { template.wordAssignments(players, short: short) }
    var cast: [GameCastMember] { SillyStoryGame.castList(template: template, casting: casting) }
    var listenSeconds: Int { timed ? SillyStoryPlayView.wordTimerSeconds : Self.untimedListenSeconds }

    /// The ask on screen and in the host's mouth, worded for the player's age.
    func ask(for slot: SillyStoryTemplate.WordSlot) -> String {
        SillyStoryRenderer.fillSetup(slot.asks.text(for: SillyStoryTemplate.band(forAge: askedOf[slot.key]?.age)), trip: trip)
    }

    /// The ask as the host says it, after the turn call: "An animal that would be bad at hide-and-seek. For example:
    /// llama, owl, or penguin." The examples are skipped when the ask already gives some ("like a llama or a shark").
    func askLine(for slot: SillyStoryTemplate.WordSlot) -> String {
        let ask = ask(for: slot)
        let examples = Array(slot.allExamples.prefix(3))
        guard !ask.lowercased().contains(" like "), !examples.isEmpty else { return ask }
        let list = examples.count > 1 ? examples.dropLast().joined(separator: ", ") + ", or " + (examples.last ?? "") : examples[0]
        return "\(ask) For example: \(list)."
    }

    /// "OK Ava, it's your turn." before each ask, said on its own with a pause after it. Nil when nobody is asked.
    func turnLine(for slot: SillyStoryTemplate.WordSlot, call: String) -> String? {
        guard let name = askedOf[slot.key]?.displayName else { return nil }
        return call.replacingOccurrences(of: "{name}", with: name)
    }

    /// The host's ways of handing the turn to a player, game-show style; `{name}` is the player.
    static let turnCalls = [
        "{name}, you're up!",
        "OK {name}, it's your turn.",
        "{name}, step right up!",
        "Next up, {name}!",
        "{name}, come on down!",
        "All right {name}, this one's for you.",
        "Let's hear from {name}!",
        "{name}, the spotlight's on you!",
        "Here we go, {name}!",
        "{name}, you're in the hot seat!"
    ]

    /// One turn call per word, at random, never the same one twice in a row.
    static func pickTurnCalls(count: Int) -> [String] {
        var picks: [String] = []
        for _ in 0..<max(0, count) {
            let choices = turnCalls.filter { $0 != picks.last }
            picks.append(choices.randomElement() ?? turnCalls[0])
        }
        return picks
    }

    /// The pause after the turn call, before the ask.
    static let pauseAfterTurnCall: Duration = .milliseconds(700)

    /// The opening: welcome, the title, the Starring cast and how it works.
    var openingLines: [String] {
        let names = cast.starring.map(\.line)
        let list = names.count > 1 ? names.dropLast().joined(separator: ", ") + ", and " + (names.last ?? "") : (names.first ?? "")
        var lines = [
            "Welcome to Family Road Show! Today's Silly Story is \(template.title).",
            "Featuring \(list).",  // spoken; "Starring" came out "staring" (Matt, Dec 23)
            "I'll ask each of you for a silly word. Just say it out loud!"
        ]
        if timed { lines.append("You have \(SillyStoryPlayView.wordTimerSeconds) seconds for each word. Here we go!") }
        return lines
    }

    /// Everything the host says that is known before play starts, to render ahead so the asks come without a wait.
    func linesToPrepare(turnCalls: [String]) -> [String] {
        let turns = slots.enumerated().compactMap { index, slot in
            turnCalls.indices.contains(index) ? turnLine(for: slot, call: turnCalls[index]) : nil
        }
        return openingLines + turns + slots.map { askLine(for: $0) } + HostLine.fixed
    }

    /// The host's fixed lines.
    enum HostLine {
        static let tryAgainClean = "Let's keep it family friendly. Try another word!"
        static let pickingClean = "Let's keep it family friendly. I'll pick one."
        static let timeUp = "Time's up! I'll pick."
        static let noProblem = "No problem! I'll pick."
        static let didntHear = "I didn't hear a word. One more time!"
        static let allDone = "That's all the words! Thank you, everyone."
        static let hereItIs = "And now, here's your story."
        static let fixed = [tryAgainClean, pickingClean, timeUp, noProblem, didntHear, allDone, hereItIs]
    }

    /// What a player said while the host listened for a word.
    enum Heard: Equatable {
        case word(String)
        /// "Skip", "pass", "you pick": the host uses the slot's example.
        case pickForMe
        /// "Say that again", "repeat": the host asks again.
        case repeatAsk
        case nothing
    }

    static func heard(_ transcript: String) -> Heard {
        let lower = transcript.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if ["skip", "pass", "next", "you pick", "pick for me", "you choose", "i don't know", "i dont know"].contains(lower)
            || lower.contains("pick for me") || lower.contains("you pick") {
            return .pickForMe
        }
        if ["repeat", "again", "what", "huh", "pardon", "say that again", "say it again", "repeat that"].contains(lower)
            || lower.contains("say that again") || lower.contains("repeat the question") {
            return .repeatAsk
        }
        let word = spokenWord(transcript)
        return word.isEmpty ? .nothing : .word(word)
    }

    /// Tidies what the speech recognizer heard into a story word: no fillers ("um", "my word is"), no end punctuation,
    /// and the capital the recognizer adds to a single word ("Elephant.") taken off, so it reads like a typed word.
    static func spokenWord(_ transcript: String) -> String {
        var text = transcript.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let fillers = ["um ", "uh ", "umm ", "uhh ", "er ", "my word is ", "i say ", "i'll say ", "how about ", "i want ", "maybe "]
        var changed = true
        while changed {
            changed = false
            for filler in fillers where text.lowercased().hasPrefix(filler) {
                text = String(text.dropFirst(filler.count))
                changed = true
            }
        }
        let words = text.split(separator: " ")
        if words.count == 1, let first = text.first, first.isUppercase, text.dropFirst().allSatisfy({ !$0.isUppercase }) {
            text = first.lowercased() + text.dropFirst()
        }
        return SillyStoryGame.cleanedWord(text)
    }
}

// MARK: - Surprise Me, hands-free

extension SillyStoryAudioPlay {
    /// The shelves Surprise Me can use: the audience's shelves (kids' for Any Age, 13+ for 13+) that have a story for
    /// these players. Also used by the phone's Surprise Me (`GameSetupView`).
    @MainActor
    static func surpriseShelves(players: [Player], audience: SurpriseAudience) -> [SillyStoryCategory] {
        let library = SillyStoryTemplateLibrary.shared
        return SillyStoryCategory.shelves(for: audience).filter { !library.eligible(in: $0, players: players).isEmpty }
    }

    /// Silly Story's part of Surprise Me (`GameSurprise`): a random shelf with a story for these players (1 to 4; every
    /// template casts stand-ins in the parts left over) and a story not yet played on this trip when there is one. Word
    /// Countdown Timer on (the microphone can't stay open for ever); a full game, not a quick one. Nil when no story
    /// fits these players.
    @MainActor
    static func surprise(trip: Trip, players: [Player], audience: SurpriseAudience, savedGames: [RoadGame]) -> SillyStoryAudioPlay? {
        let library = SillyStoryTemplateLibrary.shared
        guard let shelf = surpriseShelves(players: players, audience: audience).randomElement() else { return nil }
        let played = Set(savedGames.filter { $0.tripID == trip.id }.compactMap(\.templateID))
        guard let template = library.draw(in: shelf, players: players, playedOnTrip: played) else { return nil }
        SillyStoryFlavorStore.shared.prefetch(trip, template: template)
        return SillyStoryAudioPlay(template: template, trip: trip, players: players,
                                   casting: template.casting(players), short: false, timed: true)
    }
}
